/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Term.Screen
import Ideil.Term.Width
import Ideil.UI.Theme
import Ideil.UI.Layout.Cells
import Ideil.UI.Infoview

/-!
# Scratchpad: the pure state and its drawing

The scratchpad is a panel tab (`PanelTab.scratch`) that evaluates `#eval` and `#check` commands in
the context of the active Lean file. The engine elaborates the typed text after the last command of
the file (`Engine.evalScratch`, the `NavKind.scratch` request of the bridge, tag 10). The messages
come back as `Diag`s.

The body shows these items, under the `[Run] [Clear] [History]` button row:

* the output rows, oldest first: `›` before a command, `✓` before its results, `✗` before an error,
  and the next lines of a message indented;
* the input line `λ> …` last, with the screen cursor in it when the panel has the focus.

`scroll` counts the rows scrolled up from the bottom (0 shows the newest rows).

The input can hold more than one line. A `lean:scratch/` link of a page (`Scratch.linkPrefix`) puts
a whole code block there, with its newlines. These are the "Open in Scratchpad" links of the bundled
books (`Ideil.Project.BookLinks`). Enter sends it as it is. The input line and the command rows draw
a newline as `⏎` (`Scratch.shown`). Typed and pasted text stays one line.

The reducer (keys, mouse, the flow of request and answer, the history file) is
`Ideil/UI/RunScratch.lean`. The history itself is kept here (`pushHistory`, and `histUp` and
`histDown`, with the typed draft restored after the newest entry). It has at most `histMax` entries.
-/

namespace Ideil.UI

open Ideil.Term

/-- What an output row of the scratchpad is (its mark). -/
inductive ScratchKind
  /-- A command as typed (`›`). -/
  | cmd
  /-- An info message (`✓`): the value of an `#eval`, the type of a `#check`. -/
  | ok
  /-- An error (`✗`). -/
  | err
  /-- A warning or a note (`!`). -/
  | info
deriving Repr, BEq, Inhabited

/-- One output row. -/
structure ScratchRow where
  /-- The text of the row, without its mark. -/
  text : String
  /-- What the row is. -/
  kind : ScratchKind
deriving Repr, BEq, Inhabited

/-- The number of history entries kept (`Ideil.Project.ScratchFile.histMax` agrees). -/
def Scratch.histMax : Nat := 200

/-- The prefix of a link that puts code into the input of the scratchpad:
`lean:scratch/<percent-encoded code>`. The build of a book writes it (`Ideil.Project.BookLinks`),
and `RunWebJump.parse?` reads it. -/
def Scratch.linkPrefix : String := "lean:scratch/"

/-- The largest code (UTF-8 bytes) that such a link carries. A longer code block gets no link, and
IDEiL does not act on a longer link. -/
def Scratch.linkMaxBytes : Nat := 65536

/-- The text of the input or of a command as drawn on one row. A newline shows as `⏎`, and a tab or
a carriage return as a space. Each character stays one character, so the columns and the cursor stay
where they were. -/
def Scratch.shown (t : String) : String :=
  t.map fun c => if c == '\n' then '⏎' else if c == '\t' || c == '\r' then ' ' else c

/-- The state of the scratchpad. -/
structure ScratchState where
  /-- The text of the input line. -/
  input : String := ""
  /-- The codepoint index into `input`. -/
  cursor : Nat := 0
  /-- The commands that ran, oldest first, with no duplicates, at most `Scratch.histMax`. -/
  history : Array String := #[]
  /-- The shown entry when Up and Down go through the history (`none` is the draft). -/
  histIdx : Option Nat := none
  /-- The input as typed before Up was pressed. Down after the newest entry puts it back. -/
  draft : String := ""
  /-- The output rows, oldest first. -/
  rows : Array ScratchRow := #[]
  /-- The command in flight: its request id and text. -/
  pending? : Option (Nat × String) := none
  /-- The rows scrolled up from the bottom. -/
  scroll : Nat := 0
  /-- (GUI) The hundredths of a point scrolled further up than `scroll` rows (less than the height
  of a row), read through `subShown`.

  * With pixel chrome, the wheel scrolls the rows by points. Thus the window moves down by this
    much.
  * The row above the window is shown in part at the top, and the input line cuts its last row.
  * The value is 0 in the terminal, and after a key, a run or a clear. -/
  scrollSub : Nat := 0
  /-- True if the history file is in use (`IDEIL_SCRATCH_HISTORY` is not `off`). It is off in the
  tests. -/
  on : Bool := false
  /-- True if the history file was read (`AppJob.loadScratchHistory` answered). -/
  loaded : Bool := false
  /-- True if the input came from the link of a page (`setPageInput`) and nobody edited it after
  that. Then Enter does not run it (the Run button does). The body shows its lines, and no recovery
  copy keeps it. -/
  fromPage : Bool := false
deriving Repr, BEq, Inhabited

namespace ScratchState

/-- The prompt of the input line. -/
def prompt : String := "λ> "

/-! ### Edits of the input -/

/-- The input set to `t`, with the cursor at its end (out of the history). -/
def setInput (st : ScratchState) (t : String) : ScratchState :=
  { st with input := t, cursor := t.length, histIdx := none, fromPage := false }

/-- The input set to code `t` from the link of a page. The cursor is at its start, so the input row
shows how the code begins. The input is marked as the input of the page (`fromPage`). -/
def setPageInput (st : ScratchState) (t : String) : ScratchState :=
  { st with input := t, cursor := 0, histIdx := none, fromPage := true }

/-- `st'`, an edit of `st`. The input stays the input of the page only when its text is unchanged.
-/
def edited (st st' : ScratchState) : ScratchState :=
  { st' with fromPage := st.fromPage && st'.fromPage && st'.input == st.input }

/-- `c` inserted at the cursor. -/
def insert (st : ScratchState) (c : Char) : ScratchState :=
  let cs := st.input.toList
  let t := String.ofList (cs.take st.cursor ++ [c] ++ cs.drop st.cursor)
  { st with input := t, cursor := st.cursor + 1, histIdx := none }

/-- The character before the cursor deleted. -/
def backspace (st : ScratchState) : ScratchState :=
  if st.cursor == 0 then st else
  let cs := st.input.toList
  { st with input := String.ofList (cs.take (st.cursor - 1) ++ cs.drop st.cursor),
            cursor := st.cursor - 1, histIdx := none }

/-- The character after the cursor deleted. -/
def delete (st : ScratchState) : ScratchState :=
  let cs := st.input.toList
  if st.cursor ≥ cs.length then st else
  { st with input := String.ofList (cs.take st.cursor ++ cs.drop (st.cursor + 1)),
            histIdx := none }

/-- The cursor one character left. -/
def left (st : ScratchState) : ScratchState := { st with cursor := st.cursor - min st.cursor 1 }
/-- The cursor one character right. -/
def right (st : ScratchState) : ScratchState :=
  { st with cursor := min (st.cursor + 1) st.input.length }
/-- The cursor at the start of the input. -/
def home (st : ScratchState) : ScratchState := { st with cursor := 0 }
/-- The cursor at the end of the input. -/
def «end» (st : ScratchState) : ScratchState := { st with cursor := st.input.length }

/-- Deletes the word before the cursor (Ctrl-W or Alt-Backspace). -/
def deleteWordLeft (st : ScratchState) : ScratchState :=
  let cs := st.input.toList
  let before := cs.take st.cursor
  let trimmed := before.reverse.dropWhile (· == ' ')
  let rest := trimmed.dropWhile (fun c => c != ' ')
  let keep := rest.reverse
  { st with input := String.ofList (keep ++ cs.drop st.cursor), cursor := keep.length,
            histIdx := none }

/-! ### History -/

/-- Records `cmd` as the newest entry. An older equal entry is removed, and at most `histMax`
entries are kept. -/
def pushHistory (st : ScratchState) (cmd : String) : ScratchState :=
  let c := cmd.trimAscii.toString
  if c.isEmpty then st else
  let h := (st.history.filter (· != c)).push c
  { st with history := h.extract (h.size - min h.size Scratch.histMax) h.size }

/-- Replaces the history (the file was read): first the entries of the file, then what this session
ran. -/
def mergeHistory (st : ScratchState) (lines : Array String) : ScratchState :=
  let merged :=
    lines.foldl (fun (acc : ScratchState) l => acc.pushHistory l) { st with history := #[] }
  let merged := st.history.foldl (fun acc l => acc.pushHistory l) merged
  { merged with loaded := true }

/-- Up: the previous (older) entry. From the draft, this is the newest entry. -/
def histUp (st : ScratchState) : ScratchState :=
  if st.history.isEmpty then st else
  match st.histIdx with
  | none =>
    let i := st.history.size - 1
    { st with draft := st.input, histIdx := some i, input := st.history[i]!,
              cursor := st.history[i]!.length }
  | some 0 => st
  | some i =>
    let i := i - 1
    { st with histIdx := some i, input := st.history[i]!, cursor := st.history[i]!.length }

/-- Down: the next (newer) entry. After the newest entry, the draft again. -/
def histDown (st : ScratchState) : ScratchState :=
  match st.histIdx with
  | none => st
  | some i =>
    if i + 1 < st.history.size then
      { st with histIdx := some (i + 1), input := st.history[i + 1]!,
                cursor := st.history[i + 1]!.length }
    else { st with histIdx := none, input := st.draft, cursor := st.draft.length }

/-! ### Runs and answers -/

/-- Enter or `[Run]`: the command row, the request in flight, the input cleared, the history updated
and the view at the bottom. -/
def submit (st : ScratchState) (id : Nat) : ScratchState :=
  let cmd := st.input.trimAscii.toString
  -- a run while another is in flight supersedes it (its answer is dropped by the id)
  let rows := match st.pending? with
    | some _ => st.rows.push { text := "superseded", kind := .err }
    | none => st.rows
  { (st.pushHistory cmd) with
    rows := rows.push { text := cmd, kind := .cmd }, pending? := some (id, cmd),
    input := "", cursor := 0, histIdx := none, draft := "", scroll := 0, scrollSub := 0,
    fromPage := false }

/-- The rows of one message: the first line with the kind of the mark, and the rest as plain lines.
-/
def rowsOfDiag (d : Diag) : Array ScratchRow :=
  let kind := match d.severity with
    | .error => ScratchKind.err
    | .warning => .info
    | .info => .ok
  let ls := (d.message.splitOn "\n").toArray
  let ls := if ls.isEmpty then #[""] else ls
  ls.mapIdx fun i l => { text := l, kind := if i == 0 then kind else .info }

/-- The answer of the engine to request `id`. An answer with another id is removed. With no message,
the row is `✓ (no output)`. -/
def answer (st : ScratchState) (id : Nat) (ds : Array Diag) : ScratchState :=
  match st.pending? with
  | some (pid, _) =>
    if pid != id then st else
    let rows := if ds.isEmpty then #[({ text := "(no output)", kind := .ok } : ScratchRow)]
      else ds.foldl (fun acc d => acc ++ rowsOfDiag d) #[]
    { st with rows := st.rows ++ rows, pending? := none, scroll := 0, scrollSub := 0 }
  | none => st

/-- Ctrl-L or `[Clear]`. -/
def clear (st : ScratchState) : ScratchState :=
  { st with rows := #[], scroll := 0, scrollSub := 0 }

/-- The command of output row `i` (the nearest `›` row at or above it), for a click. -/
def commandAt (st : ScratchState) (i : Nat) : Option String := Id.run do
  let mut k := min i (st.rows.size - min st.rows.size 1)
  while k < st.rows.size do
    if st.rows[k]!.kind == .cmd then return some st.rows[k]!.text
    if k == 0 then break
    k := k - 1
  return none

/-! ### Layout -/

/-- The mark before a row and its style. -/
def mark (th : Theme) : ScratchKind → String × Style
  | .cmd => ("› ", { th.accent with bold := true })
  | .ok => ("✓ ", { fg := th.gitAdded.fg })
  | .err => ("✗ ", { fg := (th.diag .error).fg })
  | .info => ("  ", {})

/-- The drawn rows (oldest first) in a body of `n` output rows. These are the newest `n` rows,
unless the view is scrolled up. A pending command adds an `evaluating…` row at the end. -/
def visibleRows (st : ScratchState) (n : Nat) : Array ScratchRow :=
  let all := match st.pending? with
    | some _ => st.rows.push { text := "evaluating…", kind := .info }
    | none => st.rows
  let endIdx := all.size - min all.size st.scroll
  let startIdx := endIdx - min endIdx n
  all.extract startIdx endIdx

/-- The largest useful `scroll` for a body of `n` output rows. -/
def maxScroll (st : ScratchState) (n : Nat) : Nat :=
  let total := st.rows.size + (if st.pending?.isSome then 1 else 0)
  total - min total n

/-- Scrolls by `d` rows (positive is up, to older rows), clamped, in a body of `n` output rows.
After this, the rows are whole. -/
def scrollBy (st : ScratchState) (d : Int) (n : Nat) : ScratchState :=
  let s := Int.toNat (max 0 (Int.ofNat st.scroll + d))
  { st with scroll := min s (st.maxScroll n), scrollSub := 0 }

/-- The hundredths of a point by which the window moves down, in a body of `n` output rows. This is
`scrollSub` before the oldest position (where the rows are whole), and otherwise 0. -/
def subShown (st : ScratchState) (n : Nat) : Nat :=
  if st.scroll < st.maxScroll n then st.scrollSub else 0

/-- Scrolls by `d` hundredths of a point (positive is up, to older rows) over rows `ch` hundredths
high, in a body of `n` output rows. The position counts up from the newest rows (`scroll` rows and
`scrollSub`). It stays between the newest rows and the oldest whole page. -/
def scrollByHund (st : ScratchState) (d : Int) (n ch : Nat) : ScratchState :=
  let ch := max ch 1
  let mx := st.maxScroll n * ch
  let p := min mx (Int.toNat (max 0 (Int.ofNat (st.scroll * ch + st.subShown n) + d)))
  { st with scroll := p / ch, scrollSub := p % ch }

/-- The columns by which the input is scrolled, so that the cursor fits in `w` columns after the
prompt. -/
def inputScroll (st : ScratchState) (w : Nat) : Nat :=
  let avail := w - min w (prompt.length + 1)
  if avail == 0 then st.cursor else
  if st.cursor < avail then 0 else st.cursor + 1 - avail

/-- The body rectangle under the header and the button row (`bRows`). -/
def bodyRect (rc : Rect) (bRows : Nat) : Rect :=
  let top := 1 + bRows
  ⟨rc.x, rc.y + top, rc.w, rc.h - min rc.h top⟩

/-- The first row over a page's code in the body (`pageRows`). -/
def pageHead : String :=
  "Code from a page: press Run to run it (Enter does not; once edited it is yours)"

/-- The body rows (`n` of them) over the code `code` of a page (`fromPage`):

* `pageHead`;
* then the lines of the code from the first, with a tab or a carriage return as a space;
* when they do not all fit, the last row tells how many more follow.

Each row comes with `true` if it is drawn dim. -/
def pageRows (code : String) (n : Nat) : Array (String × Bool) :=
  if n == 0 then #[] else
  let ls := (code.splitOn "\n").map fun l => Scratch.shown l
  let room := n - 1
  let shown := if ls.length ≤ room then ls else ls.take (room - min room 1)
  let more := ls.length - shown.length
  let tail : List (String × Bool) := if more == 0 then [] else
    [(s!"… {more} more line{if more == 1 then "" else "s"} (→ and End move through the input)",
      true)]
  ((pageHead, false) :: (shown.map ((·, false)) ++ tail)).toArray

/-- Draws the scratchpad into the panel rectangle `rc`. `Panel.draw` drew its header and button row,
and `bRows` is the height of the button row. It draws these items:

* the output rows under their marks (a hint when there are none), or the lines of the code of a page
  (`pageRows`);
* then the input line with its prompt. -/
def draw (scr : Screen) (st : ScratchState) (rc : Rect) (th : Theme) (bRows : Nat) : Screen :=
    Id.run do
  let b := bodyRect rc bRows
  if b.h == 0 || b.w == 0 then return scr
  let mut scr := scr
  for i in [0:b.h] do
    scr := scr.fill (b.y + i) b.x b.w Cell.blank
  let n := b.h - 1
  let rows := if st.fromPage then #[] else st.visibleRows n
  if st.fromPage then
    let pr := pageRows st.input n
    for i in [0:pr.size] do
      let (t, dim) := pr[i]!
      let (x, w) := if i == 0 then (b.x, b.w) else (b.x + 2, b.w - min b.w 2)
      let sty : Style :=
        if i == 0 then { th.accent with bold := true } else if dim then th.dim else {}
      scr := scr.putStr (b.y + i) x (ellipsize t w) sty w
  else if rows.isEmpty && n > 0 then
    scr := scr.putStr b.y b.x
      " Type a command (#eval, #check, …) and press Enter; Up/Down recall, Ctrl-L clears"
      th.dim b.w
  for i in [0:rows.size] do
    let r := rows[i]!
    let (m, mst) := mark th r.kind
    scr := scr.putStr (b.y + i) b.x m mst b.w
    let w := b.w - min b.w 2
    let txtStyle : Style :=
      if r.kind == .err then { fg := (th.diag .error).fg }
      else if r.kind == .cmd then { bold := true } else {}
    scr := scr.putStr (b.y + i) (b.x + 2) (ellipsize (Scratch.shown r.text) w) txtStyle w
  -- the input line, last
  let y := b.y + n
  scr := scr.putStr y b.x prompt { th.accent with bold := true } b.w
  let sc := st.inputScroll b.w
  let shown := String.ofList ((Scratch.shown st.input).toList.drop sc)
  let w := b.w - min b.w prompt.length
  scr := scr.putStr y (b.x + prompt.length) (ellipsize shown w) {} w
  return scr

/-- The screen cursor (row, col) in the input line. -/
def cursor? (st : ScratchState) (rc : Rect) (bRows : Nat) : Option (Nat × Nat) :=
  let b := bodyRect rc bRows
  if b.h == 0 || b.w == 0 then none else
  let sc := st.inputScroll b.w
  let cx :=
    prompt.length +
      listWidth ((Scratch.shown st.input).toList.drop sc |>.take (st.cursor - min st.cursor sc))
  if cx < b.w then some (b.y + b.h - 1, b.x + cx) else none

/-- What screen row `row` of the body is:

* `some (some i)` is the output row with absolute index `i` (into `rows`, without the pending row);
* `some none` is the input line;
* `none` is outside.

When the window is moved down by part of a row (`subShown`, pixel chrome), the drawn rows start one
row earlier. Then `next` (`Mouse.nextRow`) tells that the point is on the row after the row for
which `row` stands. That is the last row of the window, shown in part over the input line. -/
def rowAt (st : ScratchState) (rc : Rect) (bRows : Nat) (row : Nat) (next : Nat := 0) :
    Option (Option Nat) :=
  let b := bodyRect rc bRows
  if b.h == 0 || row < b.y || row ≥ b.y + b.h then none else
  if row == b.y + b.h - 1 then some none else
  let n := b.h - 1
  let all := st.rows.size + (if st.pending?.isSome then 1 else 0)
  let part := st.subShown n > 0
  let endIdx := all - min all st.scroll
  let startIdx := endIdx - min endIdx (if part then n + 1 else n)
  let k := startIdx + (row - b.y) + (if part then next else 0)
  if k < endIdx && k < st.rows.size then some (some k) else none

end ScratchState

end Ideil.UI
