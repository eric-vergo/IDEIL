/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen

/-!
# VT emulator

A pure terminal emulator that is compatible with xterm. `VtScreen.feed` consumes the bytes that a
program writes to a pty. It updates a cell grid (`Ideil.Term.Cell`), the scrollback, the cursor, the
modes and the title. It also updates the replies that the program asked for (DSR and DA, read with
`takeReplies`). `render off` returns the rows to draw, with `off` rows scrolled back. The parser is
a byte state machine whose state is in the screen. Thus, chunk boundaries do not have an effect:
UTF-8 and escape sequences can be split at any place.

The semantics follow xterm (and pyte where the two agree). See `docs/design/terminal.md`.
-/

namespace Ideil.Term

/-- The terminal modes that the key encoder uses (DECCKM, bracketed paste). -/
structure TermModes where
  /-- DECCKM: arrows/Home/End as SS3 (`ESC O A`) when unmodified. -/
  appCursor : Bool := false
  /-- 2004: paste wrapped in `CSI 200~` … `CSI 201~`. -/
  bracketedPaste : Bool := false
deriving Repr, BEq, Inhabited

namespace Vt

/-- The parser's position in an escape sequence. -/
inductive PState
  /-- Between sequences: printable bytes are written to the screen. -/
  | ground
  /-- After `ESC`. -/
  | escape
  /-- In an `ESC` sequence's intermediate bytes. -/
  | escInter
  /-- In a CSI sequence (after `ESC [`). -/
  | csi
  /-- In an OSC string (after `ESC ]`). -/
  | osc
  /-- In an OSC string, after an `ESC` that can start its `ESC \` terminator. -/
  | oscEsc
  /-- In a DCS, SOS, PM or APC string, which the parser consumes and does not act on. -/
  | str
  /-- In such a string, after an `ESC` that can start its `ESC \` terminator. -/
  | strEsc
deriving Repr, BEq, Inhabited

/-- The escape-sequence parser. Its state lives in the screen, so chunk boundaries never matter. -/
structure Parser where
  /-- The current parser state. -/
  state : PState := .ground
  /-- At most 16 entries, and each saturates at 65535. An empty parameter is 0. -/
  params : Array Nat := #[]
  /-- The parameter that the parser reads now. It is `none` before its first digit. -/
  cur : Option Nat := none
  /-- `colon[i]` is true if param `i` was introduced by `:` (SGR `38:2::r:g:b`). -/
  colon : Array Bool := #[]
  /-- The parameter that the parser reads now started with `:`. -/
  curColon : Bool := false
  /-- True if the lead byte is `?` (a DEC private sequence, for example `ESC [ ? 25 h`). -/
  priv : Bool := false
  /-- The private-parameter lead byte of the sequence (`<`, `=`, `>` or `?`), 0 when there is none.
  -/
  lead : UInt8 := 0
  /-- ≤ 2 intermediates. -/
  inter : Array UInt8 := #[]
  /-- True if the sequence went over a limit or was not well formed. The parser consumes it and does
  not act on it. -/
  ignore : Bool := false
  /-- OSC payload, ≤ 4096 bytes kept. -/
  osc : ByteArray := .empty
  /-- Partial multibyte sequence carried across `feed` calls. -/
  utf8 : ByteArray := .empty
deriving Inhabited

/-- The cursor and the attributes DECSC saves with it. -/
structure Cursor where
  /-- The 0-based row. -/
  row : Nat := 0
  /-- The 0-based column. -/
  col : Nat := 0
  /-- The style new characters are written with. -/
  style : Style := {}
  /-- True if the DECAWM deferred wrap is pending: the last column was written, and the next
  printable character wraps first. -/
  wrapPending : Bool := false
  /-- DECOM, saved by DECSC. -/
  origin : Bool := false
  /-- `ESC ( 0`: DEC special graphics. -/
  graphics : Bool := false
deriving Repr, BEq, Inhabited

/-- The terminal modes a program can set. -/
structure Modes where
  /-- DECAWM: wrap to the next line at the right margin. -/
  autoWrap : Bool := true
  /-- IRM: written characters push the rest of the line to the right. -/
  insert : Bool := false
  /-- True if LNM is set: a line feed also returns to column 0. -/
  lnm : Bool := false
  /-- DECCKM: application cursor keys. -/
  appCursor : Bool := false
  /-- True if DECTCEM is set: the cursor is shown. -/
  cursorVisible : Bool := true
  /-- 2004: bracketed paste. -/
  bracketedPaste : Bool := false
  /-- True if the alternate screen is shown. -/
  altScreen : Bool := false
  /-- 0, 1000, 1002 or 1003. -/
  mouse : Nat := 0
  /-- 1006: mouse reports use the SGR encoding. -/
  mouseSgr : Bool := false
  /-- 1004: focus in/out reports. -/
  focusEvents : Bool := false
  /-- DECSCUSR parameter. -/
  cursorShape : Nat := 0
deriving Repr, BEq, Inhabited

/-- A grid of cells, row by row. -/
abbrev Grid := Array (Array Cell)

/-- The emulator state: the cell grid, scrollback, cursor, modes, title, pending replies and the
byte parser. -/
structure VtScreen where
  /-- The width in columns (at least 1). -/
  cols : Nat
  /-- The height in rows (at least 1). -/
  rows : Nat
  /-- The visible rows: `rows` arrays of `cols` cells. -/
  grid : Grid
  /-- The cursor. -/
  cur : Cursor := {}
  /-- The cursor saved by DECSC (`ESC 7`) or `CSI s`. -/
  saved : Option Cursor := none
  /-- The main grid, the cursor and the saved cursor when the alternate screen is shown. -/
  mainSaved : Option (Grid × Cursor × Option Cursor) := none
  /-- The first row of the scroll region (0-based). -/
  scrollTop : Nat := 0
  /-- The last row of the scroll region (0-based, inclusive). -/
  scrollBottom : Nat
  /-- For each column, true if the column is a tab stop. -/
  tabStops : Array Bool
  /-- The terminal modes. -/
  modes : Modes := {}
  /-- The window title set by OSC 0 or OSC 2. -/
  title : String := ""
  /-- Rows that scrolled off the top of the main screen: a ring of at most `scrollbackCap` rows.
  The oldest row is at `sbHead`, and the rows that follow it wrap round to index 0 (`sbRow`). -/
  scrollback : Array (Array Cell) := #[]
  /-- The index in `scrollback` of its oldest row. It is 0 until the ring is full. -/
  sbHead : Nat := 0
  /-- The number of scrollback rows kept (0 keeps none). -/
  scrollbackCap : Nat := 2000
  /-- DSR and DA answers. The owner writes them to the pty. -/
  pendingReplies : ByteArray := .empty
  /-- The escape-sequence parser. -/
  parser : Parser := {}
  /-- Last printed character (REP). -/
  lastChar : Option Char := none
deriving Inhabited

/-- An erased cell in the erase color `bg` (BCE). -/
@[inline] def eraseCell (bg : Color) : Cell := { style := { bg } }

/-- A row of `cols` erased cells with background `bg`. -/
def blankRow (cols : Nat) (bg : Color := .default) : Array Cell :=
  Array.replicate cols (eraseCell bg)

/-- A grid of `rows` blank rows of `cols` cells. -/
def blankGrid (cols rows : Nat) : Grid := Array.replicate rows (blankRow cols)

/-- The default tab stops: every 8th column except column 0. -/
def defaultTabs (cols : Nat) : Array Bool :=
  (Array.range cols).map fun i => i > 0 && i % 8 == 0

/-- DEC special graphics for `j k l m n q t u v w x` (the rest unchanged). -/
def decGraphics (c : Char) : Char :=
  match c with
  | 'j' => '┘' | 'k' => '┐' | 'l' => '┌' | 'm' => '└' | 'n' => '┼' | 'q' => '─'
  | 't' => '├' | 'u' => '┤' | 'v' => '┴' | 'w' => '┬' | 'x' => '│' | c => c

/-- Blank orphan halves: a `cont` cell not right of a wide glyph, a wide glyph without its
`cont`. Run after any operation that shifts cells. -/
def fixRow (row : Array Cell) : Array Cell := Id.run do
  let mut row := row
  for i in [0:row.size] do
    let c := row[i]!
    if c.cont then
      let ok := i > 0 && !row[i - 1]!.cont && charWidth row[i - 1]!.ch == 2
      if !ok then row := row.set! i { ch := ' ', style := c.style }
    else if c.ch.toNat ≥ 0x300 && charWidth c.ch == 2 then
      if !(i + 1 < row.size && row[i + 1]!.cont) then
        row := row.set! i { ch := ' ', style := c.style }
  return row

/-- Pad or truncate a row to `cols` cells. -/
def fitRow (cols : Nat) (row : Array Cell) : Array Cell :=
  if row.size == cols then row
  else if row.size < cols then row ++ blankRow (cols - row.size)
  else fixRow (row.extract 0 cols)

/-- Writes one cell. If the write puts something over half of a wide glyph, the other half becomes
blank. -/
@[inline] def putCell (row : Array Cell) (c : Nat) (cell : Cell) : Array Cell :=
  if c < row.size then
    let old := row[c]!
    let row :=
      if old.cont && c > 0 then row.set! (c - 1) { ch := ' ', style := row[c - 1]!.style } else row
    let row := if c + 1 < row.size && row[c + 1]!.cont then
      row.set! (c + 1) { ch := ' ', style := row[c + 1]!.style } else row
    row.set! c cell
  else row

/-- Erases cells `[a, b)` with `cell`. Halves of wide glyphs that the range cuts become blank. -/
def eraseRange (row : Array Cell) (a b : Nat) (cell : Cell) : Array Cell := Id.run do
  let b := min b row.size
  if a ≥ b then return row
  let mut row := row
  if a > 0 && row[a]!.cont then row := row.set! (a - 1) { ch := ' ', style := row[a - 1]!.style }
  if b < row.size && row[b]!.cont then row := row.set! b { ch := ' ', style := row[b]!.style }
  for i in [a:b] do row := row.set! i cell
  return row

/-- Inserts `n` copies of `cell` at `c`, and moves the rest to the right (cells past the edge are
dropped). -/
def insertCells (row : Array Cell) (c n : Nat) (cell : Cell) : Array Cell :=
  let w := row.size
  if c ≥ w then row else
  let n := min n (w - c)
  fixRow (row.extract 0 c ++ Array.replicate n cell ++ row.extract c (w - n))

/-- Deletes `n` cells at `c`, moves the rest to the left, and fills the end with `cell`. -/
def deleteCells (row : Array Cell) (c n : Nat) (cell : Cell) : Array Cell :=
  let w := row.size
  if c ≥ w then row else
  let n := min n (w - c)
  fixRow (row.extract 0 c ++ row.extract (c + n) w ++ Array.replicate n cell)

/-- The length in bytes of the UTF-8 sequence that starts with `lead` (2, 3 or 4). -/
def utf8Need (lead : UInt8) : Nat := if lead < 0xE0 then 2 else if lead < 0xF0 then 3 else 4

/-- Decodes a complete sequence (the lead byte and the continuation bytes). Overlong code points,
surrogates and code points out of range become U+FFFD. -/
def utf8Decode (buf : ByteArray) : Char :=
  let n := buf.size
  let b i := (buf.get! i).toNat
  let cp :=
    if n == 2 then ((b 0) &&& 0x1F) <<< 6 ||| ((b 1) &&& 0x3F)
    else if n == 3 then ((b 0) &&& 0x0F) <<< 12 ||| ((b 1) &&& 0x3F) <<< 6 ||| ((b 2) &&& 0x3F)
    else
      ((b 0) &&& 0x07) <<< 18 ||| ((b 1) &&& 0x3F) <<< 12 ||| ((b 2) &&& 0x3F) <<< 6 |||
        ((b 3) &&& 0x3F)
  let ok := (n == 2 && cp ≥ 0x80) || (n == 3 && cp ≥ 0x800 && !(cp ≥ 0xD800 && cp ≤ 0xDFFF)) ||
    (n == 4 && cp ≥ 0x10000 && cp ≤ 0x10FFFF)
  if ok then Char.ofNat cp else '�'

/-- Lossy UTF-8 decode (titles). -/
def decodeLossy (b : ByteArray) : String := Id.run do
  let mut out := ""
  let mut buf : ByteArray := .empty
  for x in b do
    if buf.size > 0 then
      if x &&& 0xC0 == 0x80 then
        buf := buf.push x
        if buf.size == utf8Need buf[0]! then
          out := out.push (utf8Decode buf)
          buf := .empty
        continue
      else
        out := out.push '�'
        buf := .empty
    if x < 0x80 then out := out.push (Char.ofNat x.toNat)
    else if x ≥ 0xC2 && x ≤ 0xF4 then buf := ByteArray.empty.push x
    else out := out.push '�'
  if buf.size > 0 then out := out.push '�'
  return out

/-- Apply SGR parameters (with `colon` sub-parameter flags) to a style. -/
def sgr (st : Style) (ps : Array Nat) (colon : Array Bool) : Style := Id.run do
  if ps.isEmpty then return {}
  let n := ps.size
  let mut st := st
  let mut i := 0
  let colour (ps : Array Nat) (k : Nat) : Option Color × Nat :=
    -- semicolon form at `k` (the selector): returns the colour and the params consumed
    match ps.getD k 0 with
    | 5 => if k + 1 < ps.size then (some (.idx (min 255 ps[k + 1]!)), 2) else (none, ps.size)
    | 2 => if k + 3 < ps.size then
        (some (.rgb (UInt8.ofNat (min 255 ps[k + 1]!)) (UInt8.ofNat (min 255 ps[k + 2]!))
          (UInt8.ofNat (min 255 ps[k + 3]!))), 4) else (none, ps.size)
    | _ => (none, ps.size)
  for _ in [0:n] do
    if i ≥ n then break
    let p := ps[i]!
    let mut j := i + 1
    for _ in [i + 1:n] do
      if colon.getD j false then j := j + 1 else break
    let subs := ps.extract (i + 1) j
    let mut next := j
    if p == 38 || p == 48 || p == 58 then
      let mut c : Option Color := none
      if subs.size > 0 then
        if subs[0]! == 5 && subs.size ≥ 2 then c := some (.idx (min 255 subs[1]!))
        else if subs[0]! == 2 && subs.size ≥ 4 then
          let k := if subs.size ≥ 5 then 2 else 1
          c := some (.rgb (UInt8.ofNat (min 255 subs[k]!)) (UInt8.ofNat (min 255 subs[k + 1]!))
            (UInt8.ofNat (min 255 subs[k + 2]!)))
      else
        let (c', used) := colour ps (i + 1)
        c := c'
        next := min n (i + 1 + used)
        if c'.isNone then next := n
      match c with
      | some cc =>
        if p == 38 then st := { st with fg := cc }
        else if p == 48 then st := { st with bg := cc }
      | none => pure ()
    else
      match p with
      | 0 => st := {}
      | 1 => st := { st with bold := true }
      | 3 => st := { st with italic := true }
      | 4 => st := { st with underline := subs.getD 0 1 != 0 }
      | 7 => st := { st with reverse := true }
      | 21 => st := { st with underline := true }
      | 22 => st := { st with bold := false }
      | 23 => st := { st with italic := false }
      | 24 => st := { st with underline := false }
      | 27 => st := { st with reverse := false }
      | 39 => st := { st with fg := .default }
      | 49 => st := { st with bg := .default }
      | p =>
        if 30 ≤ p && p ≤ 37 then st := { st with fg := .std (p - 30) }
        else if 40 ≤ p && p ≤ 47 then st := { st with bg := .std (p - 40) }
        else if 90 ≤ p && p ≤ 97 then st := { st with fg := .bright (p - 90) }
        else if 100 ≤ p && p ≤ 107 then st := { st with bg := .idx (8 + (p - 100)) }
    i := next
  return st

/-- A blank screen of `cols` × `rows` (each at least 1) that keeps up to `scrollbackCap` scrollback
rows. -/
def VtScreen.new (cols rows : Nat) (scrollbackCap : Nat := 2000) : VtScreen :=
  let cols := max 1 cols
  let rows := max 1 rows
  { cols, rows, grid := blankGrid cols rows, scrollBottom := rows - 1, tabStops := defaultTabs cols,
    scrollbackCap }

namespace VtScreen

/-- The cell for erasure: a blank, in the current background color (BCE). -/
@[inline] def bce (vt : VtScreen) : Cell := eraseCell vt.cur.style.bg

/-- Apply `f` to row `r`. -/
@[inline] def modifyRow (vt : VtScreen) (r : Nat) (f : Array Cell → Array Cell) : VtScreen :=
  { vt with grid := vt.grid.modify r f }

/-- Moves the cursor (clamped), and clears the pending wrap. -/
@[inline] def goto (vt : VtScreen) (row col : Nat) : VtScreen :=
  { vt with cur := { vt.cur with row := min row (vt.rows - 1), col := min col (vt.cols - 1),
                                 wrapPending := false } }

/-- Appends `row` to the scrollback. When the scrollback holds `scrollbackCap` rows, `row` takes
the place of the oldest row. Thus the scrollback never holds more than `scrollbackCap` rows, and a
row costs the same work whatever the number of rows. -/
def pushScrollback (vt : VtScreen) (row : Array Cell) : VtScreen :=
  if vt.scrollbackCap == 0 then vt else
  if vt.scrollback.size < vt.scrollbackCap then { vt with scrollback := vt.scrollback.push row }
  else
    let h := vt.sbHead % vt.scrollback.size
    { vt with scrollback := vt.scrollback.set! h row, sbHead := (h + 1) % vt.scrollback.size }

/-- The scrollback rows from the oldest to the newest. This copies every row reference, so only a
resize and the tests use it. -/
def sbRows (vt : VtScreen) : Array (Array Cell) :=
  let n := vt.scrollback.size
  let h := if n == 0 then 0 else vt.sbHead % n
  vt.scrollback.extract h n ++ vt.scrollback.extract 0 h

/-- The scrollback row `i`, counted from the oldest (0). -/
def sbRow (vt : VtScreen) (i : Nat) : Array Cell :=
  let n := vt.scrollback.size
  if n == 0 then #[] else vt.scrollback.getD ((vt.sbHead + i) % n) #[]

/-- Scrolls rows `[top, bot]` up by `n`. The dropped rows go to the scrollback when `toSb` is true.
-/
def scrollUp (vt : VtScreen) (top bot n : Nat) (toSb : Bool := false) : VtScreen := Id.run do
  if top > bot || bot ≥ vt.rows then return vt
  let n := min n (bot + 1 - top)
  if n == 0 then return vt
  let blank := blankRow vt.cols vt.cur.style.bg
  let g := vt.grid
  let mut vt := { vt with grid := #[] }
  if toSb then
    for i in [top:top + n] do vt := vt.pushScrollback g[i]!
  let g := g.extract 0 top ++ g.extract (top + n) (bot + 1) ++ Array.replicate n blank ++
    g.extract (bot + 1) g.size
  return { vt with grid := g }

/-- Scrolls rows `[top, bot]` down by `n` (blank rows come in at `top`). -/
def scrollDown (vt : VtScreen) (top bot n : Nat) : VtScreen := Id.run do
  if top > bot || bot ≥ vt.rows then return vt
  let n := min n (bot + 1 - top)
  if n == 0 then return vt
  let blank := blankRow vt.cols vt.cur.style.bg
  let g := vt.grid
  let vt := { vt with grid := #[] }
  let g := g.extract 0 top ++ Array.replicate n blank ++ g.extract top (bot + 1 - n) ++
    g.extract (bot + 1) g.size
  return { vt with grid := g }

/-- IND / LF: down one row, scrolling the region at its bottom (into scrollback when the region is
the whole main screen). -/
def index (vt : VtScreen) : VtScreen :=
  let vt := { vt with cur.wrapPending := false }
  if vt.cur.row == vt.scrollBottom then
    vt.scrollUp vt.scrollTop vt.scrollBottom 1
      (vt.scrollTop == 0 && vt.scrollBottom + 1 == vt.rows && !vt.modes.altScreen)
  else if vt.cur.row + 1 < vt.rows then { vt with cur.row := vt.cur.row + 1 }
  else vt

/-- RI: up one row, scrolling the region down at its top. -/
def reverseIndex (vt : VtScreen) : VtScreen :=
  let vt := { vt with cur.wrapPending := false }
  if vt.cur.row == vt.scrollTop then vt.scrollDown vt.scrollTop vt.scrollBottom 1
  else if vt.cur.row > 0 then { vt with cur.row := vt.cur.row - 1 }
  else vt

/-- Writes the printable character `ch` at the cursor. The function handles DEC graphics, wide
glyphs, auto-wrap, insert mode and the deferred wrap. It drops zero-width characters. It also drops
the bidirectional and invisible format characters (`Ideil.Core.Invisible`), as terminals that give
them no width do. -/
def printChar (vt : VtScreen) (ch : Char) : VtScreen := Id.run do
  let ch := if vt.cur.graphics then decGraphics ch else ch
  let w := charWidth ch
  if w == 0 || Ideil.Core.Invisible.isFlagged ch then return vt
  let mut vt := vt
  let autoWrap := vt.modes.autoWrap
  if vt.cur.wrapPending && autoWrap then
    vt := { vt with cur.col := 0 }
    vt := vt.index
  let cols := vt.cols
  let mut col := vt.cur.col
  if w == 2 && col + 1 ≥ cols then
    if cols < 2 then return vt
    if autoWrap then
      vt := { vt with cur.col := 0 }
      vt := vt.index
      col := 0
    else col := cols - 2
  let row := vt.cur.row
  let st := vt.cur.style
  let ins := vt.modes.insert
  vt := vt.modifyRow row fun r =>
    let r := if ins then insertCells r col w (eraseCell .default) else r
    let r := putCell r col { ch, style := st }
    if w == 2 then putCell r (col + 1) { ch := ' ', style := st, cont := true } else r
  let nc := col + w
  if nc ≥ cols then
    vt := { vt with cur.col := cols - 1, cur.wrapPending := autoWrap }
  else
    vt := { vt with cur.col := nc, cur.wrapPending := false }
  return { vt with lastChar := some ch }

/-- Queue `s` as bytes for the program to read (a DSR or DA answer). -/
def reply (vt : VtScreen) (s : String) : VtScreen :=
  { vt with pendingReplies := vt.pendingReplies ++ s.toUTF8 }

/-- The first tab stop after column `col`, or the last column when there is none. -/
def nextTab (vt : VtScreen) (col : Nat) : Nat := Id.run do
  for i in [col + 1:vt.cols] do
    if vt.tabStops.getD i false then return i
  return vt.cols - 1

/-- The last tab stop before column `col`, or column 0 when there is none. -/
def prevTab (vt : VtScreen) (col : Nat) : Nat := Id.run do
  let mut best := 0
  for i in [1:col] do
    if vt.tabStops.getD i false then best := i
  return best

/-- Executes the C0 control byte `b` (BS, HT, LF/VT/FF, CR). BEL and the other bytes are ignored. -/
def execC0 (vt : VtScreen) (b : UInt8) : VtScreen :=
  match b with
  | 0x07 => vt  -- the bell: nothing to show
  | 0x08 =>
    if vt.cur.wrapPending then { vt with cur.wrapPending := false }
    else { vt with cur.col := vt.cur.col - 1 }
  | 0x09 => { vt with cur.col := vt.nextTab vt.cur.col, cur.wrapPending := false }
  | 0x0A | 0x0B | 0x0C =>
    let vt := vt.index
    if vt.modes.lnm then { vt with cur.col := 0 } else vt
  | 0x0D => { vt with cur.col := 0, cur.wrapPending := false }
  | _ => vt

/-- DECSC: remember the cursor and its attributes. -/
def saveCursor (vt : VtScreen) : VtScreen := { vt with saved := some vt.cur }

/-- DECRC: restore the saved cursor (clamped to the screen), or the default one when none was saved.
-/
def restoreCursor (vt : VtScreen) : VtScreen :=
  let c := vt.saved.getD {}
  { vt with cur := { c with row := min c.row (vt.rows - 1), col := min c.col (vt.cols - 1) } }

/-- Changes to the alternate screen (a blank grid), and keeps the main grid. With `saveCur`, the
cursor is saved first. If the alternate screen is already shown, the function does nothing. -/
def enterAlt (vt : VtScreen) (saveCur : Bool) : VtScreen :=
  if vt.modes.altScreen then vt else
  let vt := if saveCur then vt.saveCursor else vt
  { vt with mainSaved := some (vt.grid, vt.cur, vt.saved), grid := blankGrid vt.cols vt.rows,
            modes.altScreen := true }

/-- Goes back to the main screen. With `restoreCur`, the cursor and the saved cursor from before the
change are restored. -/
def leaveAlt (vt : VtScreen) (restoreCur : Bool) : VtScreen :=
  match vt.mainSaved with
  | some (g, c, s) =>
    let vt := { vt with grid := g, mainSaved := none, modes.altScreen := false }
    if restoreCur then
      { vt with cur := { c with row := min c.row (vt.rows - 1), col := min c.col (vt.cols - 1) },
                saved := s }
    else vt
  | none => { vt with modes.altScreen := false }

/-- RIS: everything back to `new` except scrollback, title and unsent replies. -/
def fullReset (vt : VtScreen) : VtScreen :=
  { VtScreen.new vt.cols vt.rows vt.scrollbackCap with
    scrollback := vt.scrollback, sbHead := vt.sbHead, title := vt.title,
    pendingReplies := vt.pendingReplies }

/-- Sets (`on`) or resets mode number `p`. `priv` tells if the sequence had the `?` lead. Unknown
modes are ignored. -/
def setMode (vt : VtScreen) (priv : Bool) (p : Nat) (on : Bool) : VtScreen :=
  if !priv then
    match p with
    | 4 => { vt with modes.insert := on }
    | 20 => { vt with modes.lnm := on }
    | _ => vt
  else
    match p with
    | 1 => { vt with modes.appCursor := on }
    | 6 => ({ vt with cur.origin := on }).goto (if on then vt.scrollTop else 0) 0
    | 7 =>
      { vt with modes.autoWrap := on, cur.wrapPending := if on then vt.cur.wrapPending else false }
    | 25 => { vt with modes.cursorVisible := on }
    | 47 | 1047 => if on then vt.enterAlt false else vt.leaveAlt false
    | 1048 => if on then vt.saveCursor else vt.restoreCursor
    | 1049 => if on then vt.enterAlt true else vt.leaveAlt true
    | 1000 | 1002 | 1003 => { vt with modes.mouse := if on then p else 0 }
    | 1004 => { vt with modes.focusEvents := on }
    | 1006 => { vt with modes.mouseSgr := on }
    | 2004 => { vt with modes.bracketedPaste := on }
    | _ => vt

/-- Erase in display. -/
def eraseDisplay (vt : VtScreen) (m : Nat) : VtScreen := Id.run do
  let cell := vt.bce
  let blank := blankRow vt.cols cell.style.bg
  let (r, c) := (vt.cur.row, vt.cur.col)
  match m with
  | 0 =>
    let mut vt := vt.modifyRow r (eraseRange · c vt.cols cell)
    for i in [r + 1:vt.rows] do vt := { vt with grid := vt.grid.set! i blank }
    return vt
  | 1 =>
    let mut vt := vt.modifyRow r (eraseRange · 0 (c + 1) cell)
    for i in [0:r] do vt := { vt with grid := vt.grid.set! i blank }
    return vt
  | 2 => return { vt with grid := Array.replicate vt.rows blank }
  | 3 => return { vt with scrollback := #[], sbHead := 0 }
  | _ => return vt

/-- EL, erase in the line: `m` = 0 from the cursor to the end, 1 from the start to the cursor, 2 the
whole line. -/
def eraseLine (vt : VtScreen) (m : Nat) : VtScreen :=
  let cell := vt.bce
  let c := vt.cur.col
  match m with
  | 0 => vt.modifyRow vt.cur.row (eraseRange · c vt.cols cell)
  | 1 => vt.modifyRow vt.cur.row (eraseRange · 0 (c + 1) cell)
  | 2 => vt.modifyRow vt.cur.row (eraseRange · 0 vt.cols cell)
  | _ => vt

/-- True if the cursor row is in the scroll region. -/
def inRegion (vt : VtScreen) : Bool := vt.scrollTop ≤ vt.cur.row && vt.cur.row ≤ vt.scrollBottom

/-- CUP/HVP/VPA row (1-based `p`, origin-aware). -/
def absRow (vt : VtScreen) (p : Nat) : Nat :=
  let r := p - 1
  if vt.cur.origin then min (vt.scrollTop + r) vt.scrollBottom else min r (vt.rows - 1)

/-- DECSTR: resets the modes, the cursor style, the scroll region and the saved cursor. The contents
of the screen stay. -/
def softReset (vt : VtScreen) : VtScreen :=
  { vt with modes := { vt.modes with insert := false, autoWrap := true, cursorVisible := true,
                                     appCursor := false },
            cur := { vt.cur with style := {}, origin := false, graphics := false,
                                 wrapPending := false },
            scrollTop := 0, scrollBottom := vt.rows - 1, saved := none }

/-- Executes the collected CSI sequence that ends in `final`: cursor movement, erase, scroll, modes,
SGR and the status reports. Unknown sequences are ignored. -/
def csiDispatch (vt : VtScreen) (final : UInt8) : VtScreen := Id.run do
  let p := vt.parser
  let ps := p.params
  let arg (i : Nat) (d : Nat) : Nat := let v := ps.getD i 0; if v == 0 then d else v
  let n := arg 0 1
  let (row, col) := (vt.cur.row, vt.cur.col)
  let lead := p.lead
  if p.inter.size > 0 then
    -- DECSCUSR `CSI n SP q`, DECSTR `CSI ! p`; the rest is consumed
    if p.inter == #[0x20] && final == 'q'.toUInt8 then
      return { vt with modes.cursorShape := ps.getD 0 0 }
    if p.inter == #[0x21] && final == 'p'.toUInt8 && lead == 0 then return vt.softReset
    return vt
  if lead != 0 && lead != '?'.toUInt8 then
    -- `CSI > c`: secondary DA; everything else with `<`/`=`/`>` is consumed
    if lead == '>'.toUInt8 && final == 'c'.toUInt8 && ps.getD 0 0 == 0 then
      return vt.reply "\x1b[>0;0;0c"
    return vt
  if p.priv then
    match Char.ofNat final.toNat with
    | 'h' => return ps.foldl (fun v m => v.setMode true m true) vt
    | 'l' => return ps.foldl (fun v m => v.setMode true m false) vt
    | 'n' =>
      if ps.getD 0 0 == 6 then
        let r := if vt.cur.origin then row - vt.scrollTop else row
        return vt.reply s!"\x1b[?{r + 1};{col + 1}R"
      return vt
    | 'J' => return vt.eraseDisplay (ps.getD 0 0)
    | 'K' => return vt.eraseLine (ps.getD 0 0)
    | _ => return vt
  match Char.ofNat final.toNat with
  | 'A' =>
    let lim := if vt.inRegion then vt.scrollTop else 0
    return vt.goto (max lim (row - n)) col
  | 'B' | 'e' =>
    let lim := if vt.inRegion then vt.scrollBottom else vt.rows - 1
    return vt.goto (min lim (row + n)) col
  | 'C' | 'a' => return vt.goto row (col + n)
  | 'D' => return vt.goto row (col - n)
  | 'E' =>
    let lim := if vt.inRegion then vt.scrollBottom else vt.rows - 1
    return vt.goto (min lim (row + n)) 0
  | 'F' =>
    let lim := if vt.inRegion then vt.scrollTop else 0
    return vt.goto (max lim (row - n)) 0
  | 'G' | '`' => return vt.goto row (n - 1)
  | 'H' | 'f' => return vt.goto (vt.absRow (arg 0 1)) (arg 1 1 - 1)
  | 'd' => return vt.goto (vt.absRow n) col
  | 'I' =>
    let mut c := col
    for _ in [0:min n vt.cols] do c := vt.nextTab c
    return vt.goto row c
  | 'Z' =>
    let mut c := col
    for _ in [0:min n vt.cols] do c := vt.prevTab c
    return vt.goto row c
  | 'J' => return vt.eraseDisplay (ps.getD 0 0)
  | 'K' => return vt.eraseLine (ps.getD 0 0)
  | 'L' =>
    if !vt.inRegion then return vt
    return (vt.scrollDown row vt.scrollBottom n).goto row 0
  | 'M' =>
    if !vt.inRegion then return vt
    return (vt.scrollUp row vt.scrollBottom n).goto row 0
  | 'P' => let cell := vt.bce; return { (vt.modifyRow row (deleteCells · col n cell))
      with cur.wrapPending := false }
  | '@' => let cell := vt.bce; return { (vt.modifyRow row (insertCells · col n cell))
      with cur.wrapPending := false }
  | 'X' => let cell := vt.bce; return { (vt.modifyRow row (eraseRange · col (col + n) cell))
      with cur.wrapPending := false }
  | 'S' => return vt.scrollUp vt.scrollTop vt.scrollBottom n
  | 'T' => return vt.scrollDown vt.scrollTop vt.scrollBottom n
  | 'b' =>
    match vt.lastChar with
    | some ch =>
      let mut vt := vt
      for _ in [0:min n (vt.cols * vt.rows)] do vt := vt.printChar ch
      return vt
    | none => return vt
  | 'c' => return if ps.getD 0 0 == 0 then vt.reply "\x1b[?62;22c" else vt
  | 'g' =>
    match ps.getD 0 0 with
    | 0 => return { vt with tabStops := vt.tabStops.set! col false }
    | 3 => return { vt with tabStops := Array.replicate vt.cols false }
    | _ => return vt
  | 'h' => return ps.foldl (fun v m => v.setMode false m true) vt
  | 'l' => return ps.foldl (fun v m => v.setMode false m false) vt
  | 'm' => return { vt with cur.style := sgr vt.cur.style ps p.colon }
  | 'n' =>
    match ps.getD 0 0 with
    | 5 => return vt.reply "\x1b[0n"
    | 6 =>
      let r := if vt.cur.origin then row - vt.scrollTop else row
      return vt.reply s!"\x1b[{r + 1};{col + 1}R"
    | _ => return vt
  | 'r' =>
    let top := arg 0 1 - 1
    let bot := min (arg 1 vt.rows) vt.rows - 1
    if top < bot then
      let vt := { vt with scrollTop := top, scrollBottom := bot }
      return vt.goto (if vt.cur.origin then top else 0) 0
    return vt
  | 's' => return if ps.isEmpty then vt.saveCursor else vt
  | 'u' => return vt.restoreCursor
  | 't' => return if ps.getD 0 0 == 18 then vt.reply s!"\x1b[8;{vt.rows};{vt.cols}t" else vt
  | _ => return vt

/-- Executes the collected ESC sequence that ends in `final` (save and restore cursor, IND, NEL,
HTS, RI, RIS, charset selection, DECALN). -/
def escDispatch (vt : VtScreen) (final : UInt8) : VtScreen :=
  let inter := vt.parser.inter
  if inter.size > 0 then
    let i := inter[0]!
    if i == '('.toUInt8 then { vt with cur.graphics := final == '0'.toUInt8 }
    else if i == '#'.toUInt8 && final == '8'.toUInt8 then
      let g := Array.replicate vt.rows (Array.replicate vt.cols { ch := 'E' : Cell })
      ({ vt with grid := g, scrollTop := 0, scrollBottom := vt.rows - 1 }).goto 0 0
    else vt
  else
    match Char.ofNat final.toNat with
    | '7' => vt.saveCursor
    | '8' => vt.restoreCursor
    | 'D' => vt.index
    | 'E' => { vt.index with cur.col := 0 }
    | 'H' => { vt with tabStops := vt.tabStops.set! vt.cur.col true }
    | 'M' => vt.reverseIndex
    | 'c' => vt.fullReset
    | _ => vt

/-- Execute the collected OSC string: `0;title` and `2;title` set the title, every other number is
ignored. -/
def oscDispatch (vt : VtScreen) : VtScreen := Id.run do
  let b := vt.parser.osc
  let mut num := 0
  let mut i := 0
  let mut sawDigit := false
  for x in b do
    if x ≥ 0x30 && x ≤ 0x39 then
      num := min 65535 (num * 10 + (x - 0x30).toNat); i := i + 1; sawDigit := true
    else break
  if !sawDigit || b.get! i != ';'.toUInt8 then return vt
  if num == 0 || num == 2 then return { vt with title := decodeLossy (b.extract (i + 1) b.size) }
  return vt

/-- Moves the parser to state `s`. The collected parameters stay. -/
@[inline] def setState (vt : VtScreen) (s : PState) : VtScreen := { vt with parser.state := s }

/-- Enter the escape state with a fresh sequence. -/
@[inline] def toEscape (vt : VtScreen) : VtScreen :=
  { vt with parser := { state := .escape } }

/-- Goes back to the ground state, and drops the collected sequence. -/
@[inline] def toGround (vt : VtScreen) : VtScreen := { vt with parser := {} }

/-- One byte, with no partial UTF-8 pending. -/
def stepByte (vt : VtScreen) (b : UInt8) : VtScreen :=
  match vt.parser.state with
  | .ground =>
    if b ≥ 0x20 && b < 0x7f then vt.printChar (Char.ofNat b.toNat)
    else if b == 0x1b then vt.toEscape
    else if b < 0x20 then vt.execC0 b
    else if b == 0x7f then vt
    else if b ≥ 0xC2 && b ≤ 0xF4 then { vt with parser.utf8 := ByteArray.empty.push b }
    else vt.printChar '�'
  | .osc | .oscEsc =>
    let st := vt.parser.state
    if st == .oscEsc then
      if b == '\\'.toUInt8 then (vt.oscDispatch).toGround
      else
        -- ESC not followed by `\`: the OSC ends and ESC starts a new sequence
        let vt := (vt.oscDispatch).toEscape
        if b == 0x1b then vt else stepEsc vt b
    else if b == 0x07 then (vt.oscDispatch).toGround
    else if b == 0x1b then vt.setState .oscEsc
    else if b == 0x18 || b == 0x1a then vt.toGround
    else if b < 0x20 then vt
    else if vt.parser.osc.size < 4096 then { vt with parser.osc := vt.parser.osc.push b }
    else vt
  | .str | .strEsc =>
    if vt.parser.state == .strEsc then
      if b == '\\'.toUInt8 then vt.toGround
      else if b == 0x1b then vt.setState .strEsc
      else if b == 0x18 || b == 0x1a then vt.toGround
      else vt.setState .str
    else if b == 0x1b then vt.setState .strEsc
    else if b == 0x18 || b == 0x1a then vt.toGround
    else vt
  | _ =>
    if b == 0x1b then vt.toEscape
    else if b == 0x18 || b == 0x1a then vt.toGround
    else if b < 0x20 then vt.execC0 b
    else if vt.parser.state == .csi then stepCsi vt b
    else stepEsc vt b
where
  stepEsc (vt : VtScreen) (b : UInt8) : VtScreen :=
    if b == 0x7f || b ≥ 0x80 then vt
    else if b < 0x30 then
      -- intermediate
      let p := vt.parser
      { vt with parser := { p with state := .escInter,
                                   inter := if p.inter.size < 2 then p.inter.push b else p.inter } }
    else if vt.parser.state == .escInter then (vt.escDispatch b).toGround
    else match Char.ofNat b.toNat with
      | '[' => { vt with parser := { state := .csi } }
      | ']' => { vt with parser := { state := .osc } }
      | 'P' | 'X' | '^' | '_' => { vt with parser := { state := .str } }
      | _ => (vt.escDispatch b).toGround
  stepCsi (vt : VtScreen) (b : UInt8) : VtScreen :=
    let p := vt.parser
    if b ≥ 0x30 && b ≤ 0x39 then
      { vt with parser.cur := some (min 65535 ((p.cur.getD 0) * 10 + (b - 0x30).toNat)) }
    else if b == ';'.toUInt8 || b == ':'.toUInt8 then
      let full := p.params.size ≥ 16
      { vt with parser := { p with
          params := if full then p.params else p.params.push (p.cur.getD 0),
          colon := if full then p.colon else p.colon.push p.curColon,
          cur := none, curColon := b == ':'.toUInt8 } }
    else if b ≥ 0x3c && b ≤ 0x3f then
      if p.params.isEmpty && p.cur.isNone && p.lead == 0 then
        { vt with parser := { p with lead := b, priv := b == '?'.toUInt8 } }
      else { vt with parser.ignore := true }
    else if b ≥ 0x20 && b < 0x30 then
      if p.inter.size < 2 then { vt with parser.inter := p.inter.push b }
      else { vt with parser.ignore := true }
    else if b ≥ 0x40 && b ≤ 0x7e then
      let p := if p.cur.isSome || p.params.size > 0 then
        if p.params.size ≥ 16 then p
        else { p with params := p.params.push (p.cur.getD 0), colon := p.colon.push p.curColon }
      else p
      let vt := { vt with parser := p }
      if p.ignore then vt.toGround else (vt.csiDispatch b).toGround
    else vt

/-- One byte of input. -/
def step (vt : VtScreen) (b : UInt8) : VtScreen :=
  let u := vt.parser.utf8
  if u.size == 0 then vt.stepByte b
  else if b &&& 0xC0 == 0x80 then
    let u := u.push b
    if u.size == utf8Need u[0]! then
      ({ vt with parser.utf8 := .empty }).printChar (utf8Decode u)
    else { vt with parser.utf8 := u }
  else
    (({ vt with parser.utf8 := .empty }).printChar '�').stepByte b

/-- Feed the bytes a program wrote to its pty. -/
def feed (vt : VtScreen) (b : ByteArray) : VtScreen := Id.run do
  if b.size == 0 then return vt
  let mut vt := vt
  for x in b do vt := vt.step x
  return vt

/-- `g` fitted to `cols` × `rows`. The rows are padded or cut, and new rows are blank. -/
def resizeGrid (g : Grid) (cols rows : Nat) : Grid :=
  let g := g.map (fitRow cols)
  if g.size ≥ rows then g.extract 0 rows else g ++ Array.replicate (rows - g.size) (blankRow cols)

/-- The rows of the main screen follow the cursor, as in xterm.

* Fewer rows: the top rows go to the scrollback, so the cursor row stays at the same distance from
  the bottom. The rows below the cursor are dropped first.
* More rows: rows come back from the scrollback above the content.

The alternate screen stays at the top-left, because full-screen programs draw again. -/
def resizeRows (vt : VtScreen) (rows : Nat) : VtScreen :=
  if vt.modes.altScreen || rows == vt.rows then vt else
  let shift (d : Int) (c : Cursor) : Cursor := { c with row := (Int.ofNat c.row + d).toNat }
  if rows < vt.rows then
    let drop := (vt.cur.row + 1) - rows  -- 0 when the cursor row stays visible
    if drop == 0 then vt else
    let vt := (vt.grid.extract 0 drop).foldl pushScrollback vt
    { vt with grid := vt.grid.extract drop vt.grid.size, cur := shift (-(drop : Int)) vt.cur,
              saved := vt.saved.map (shift (-(drop : Int))) }
  else
    let n := vt.scrollback.size
    let pull := min (rows - vt.rows) n
    if pull == 0 then vt else
    let sb := vt.sbRows
    { vt with grid := (sb.extract (n - pull) n).map (fitRow vt.cols) ++ vt.grid,
              scrollback := sb.extract 0 (n - pull), sbHead := 0, cur := shift (pull : Int) vt.cur,
              saved := vt.saved.map (shift (pull : Int)) }

/-- Sets a new size. The rows of the main screen follow the cursor (`resizeRows`), and the alternate
screen stays at the top-left. The cursor is clamped, and the scroll region and the tab stops are
reset. -/
def resize (vt : VtScreen) (cols rows : Nat) : VtScreen :=
  let cols := max 1 cols
  let rows := max 1 rows
  if cols == vt.cols && rows == vt.rows then vt else
  let vt := vt.resizeRows rows
  let clampC (c : Cursor) : Cursor :=
    { c with row := min c.row (rows - 1), col := min c.col (cols - 1), wrapPending := false }
  { vt with cols, rows, grid := resizeGrid vt.grid cols rows,
            mainSaved := vt.mainSaved.map fun (g, c, s) =>
              (resizeGrid g cols rows, clampC c, s.map clampC),
            cur := clampC vt.cur, saved := vt.saved.map clampC, scrollTop := 0,
            scrollBottom := rows - 1,
            tabStops := defaultTabs cols }

/-- The replies that the program has not received yet (to write to the pty), and the screen with no
replies left. -/
def takeReplies (vt : VtScreen) : VtScreen × ByteArray :=
  ({ vt with pendingReplies := .empty }, vt.pendingReplies)

/-- The number of scrollback rows, the largest useful scroll offset. -/
def maxScroll (vt : VtScreen) : Nat := vt.scrollback.size

/-- The rows to draw: with `off > 0` the last `off` scrollback rows precede the grid. -/
def render (vt : VtScreen) (off : Nat) : Array (Array Cell) :=
  if off == 0 then vt.grid else
  let n := vt.scrollback.size
  let off := min off n
  -- only the rows on the screen: the work does not grow with the scrollback
  let sb := (Array.range (min off vt.rows)).map fun i => fitRow vt.cols (vt.sbRow (n - off + i))
  (sb ++ vt.grid).extract 0 vt.rows

/-- The cursor (row, col) on the rendered grid. It is none when DECTCEM hid it or the view is
scrolled. -/
def cursorPos? (vt : VtScreen) (off : Nat) : Option (Nat × Nat) :=
  if off > 0 || !vt.modes.cursorVisible then none else some (vt.cur.row, vt.cur.col)

/-- Text of grid row `r` (continuation cells skipped, trailing spaces stripped). -/
def rowText (vt : VtScreen) (r : Nat) : String :=
  let s := (vt.grid.getD r #[]).foldl (fun acc c => if c.cont then acc else acc.push c.ch) ""
  String.ofList (s.toList.reverse.dropWhile (· == ' ')).reverse

/-- The modes that the key encoder uses. -/
def termModes (vt : VtScreen) : TermModes :=
  { appCursor := vt.modes.appCursor, bracketedPaste := vt.modes.bracketedPaste }

end VtScreen

export VtScreen (feed resize takeReplies maxScroll render cursorPos? rowText termModes)

end Vt
end Ideil.Term
