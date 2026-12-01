/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# The colors of the terminal

In the terminal UI, some themes draw with the default foreground and background of the terminal and
its 16 palette entries. Thus, IDEiL does not know those colors. At start-up, the terminal shell asks
the terminal for them. It sends these queries, each ended by ST (`ESC \`):

* `OSC 10 ; ?` (the default foreground);
* `OSC 11 ; ?` (the default background);
* `OSC 4 ; n ; ?` for `n` from 0 to 15.

Then it sends a Primary Device Attributes request (`CSI c`). Terminals answer in order, and almost
all of them answer the last request. Thus, the answer to the last request means that all the color
answers are in.

The answers come back on the input of the terminal, mixed with what the user types. The input
decoder (`Ideil.Term.Input`) finds them and gives them to this module. The terminal is a source that
IDEiL does not trust:

* an answer is at most `maxBody` bytes between `ESC ]` and its terminator (BEL or ST);
* the parse is strict. The answer is `10;`, `11;` or `4;n;` with `n` below 16, then `rgb:` and three
  channels of 1 to 4 hex digits, separated by `/`;
* the decoder drops all other text.

An answer can change only the stored colors (`Store`), and only when the query window is open
(`Window`). The window is open from the query until the attributes answer or `limitMs`, whichever
comes first.

The store is plain data. It holds 18 palette words (`RRGGBBAA`, the palette word of the IDEiL GUI).
These are the default foreground, the default background and the 16 entries, in that order. An entry
without an answer is 0 (alpha 0). An answered color has alpha `0xFF`.
-/

namespace Ideil.Term.ColorQuery

/-- How long the query window stays open after the query is sent, in milliseconds. The start-up
never waits for it, because the normal input loop reads the answers. A quit in the window waits at
most for the rest of the window, unless the terminal answered before then (`Window.exitWaitMs`). -/
def limitMs : Nat := 500

/-- The longest OSC body (the bytes between `ESC ]` and the terminator) that the decoder keeps. The
longest color answer, `4;15;rgb:ffff/ffff/ffff`, is 23 bytes. -/
def maxBody : Nat := 64

/-- The number of stored colours: the default foreground and background and 16 palette entries. -/
def entries : Nat := 18

/-- String terminator, `ESC \`. -/
private def st : String := "\x1b\\"

/-- The query: the default foreground and background, the 16 palette entries, then the device
attributes request whose answer closes the window. -/
def query : String := Id.run do
  let mut q := s!"\x1b]10;?{st}\x1b]11;?{st}"
  for n in [0:16] do
    q := q ++ s!"\x1b]4;{n};?{st}"
  return q ++ "\x1b[c"

/-- What the decoder found in the input. It is a color answer (store entry `i`, palette word `w`), a
device attributes answer, or an OSC string that was dropped. -/
inductive Reply where
  /-- A color answer for store entry `i` with palette word `w`. Entry 0 is the foreground, 1 is the
  background, and `2 + n` is palette entry `n`. -/
  | color (i : Nat) (w : UInt32)
  /-- A device attributes answer (`CSI ? … c` or `CSI > … c`). -/
  | attrs
  /-- An OSC string that is not a color answer, or that is not well formed, or that is too long. -/
  | dropped
deriving Repr, BEq, Inhabited

/-! ## The strict parser -/

/-- The outcome of the read of a part of an answer. This is the value and the bytes after it, or
`more` (the input ended in the part), or `bad` (the part does not match). -/
inductive Res (α : Type) where
  /-- Reads `a`. `rest` follows. -/
  | ok (a : α) (rest : List UInt8)
  /-- The input ended before the part did. -/
  | more
  /-- The input does not match. -/
  | bad

/-- The bytes `lit` exactly. -/
def lit (l : List UInt8) (bs : List UInt8) : Res Unit :=
  match l, bs with
  | [], rest => .ok () rest
  | _ :: _, [] => .more
  | a :: l, b :: bs => if a == b then lit l bs else .bad

/-- The value of a hex digit. -/
def hexVal? (b : UInt8) : Option Nat :=
  if b ≥ 0x30 && b ≤ 0x39 then some (b.toNat - 0x30)
  else if b ≥ 0x61 && b ≤ 0x66 then some (b.toNat - 0x61 + 10)
  else if b ≥ 0x41 && b ≤ 0x46 then some (b.toNat - 0x41 + 10)
  else none

/-- A channel: 1 to 4 hex digits, scaled to 8 bits (`v · 255 / (16ᵈ − 1)`, rounded). The channel
ends at `stop` (consumed), or at the end of the input when `stop` is `none`. -/
def channel (stop : Option UInt8) (bs : List UInt8) : Res UInt8 := Id.run do
  let mut v := 0
  let mut d := 0
  let mut cur := bs
  for _ in [0:6] do
    match cur with
    | [] =>
      if stop.isNone && d > 0 then
        let m := 16 ^ d - 1
        return .ok ((v * 255 + m / 2) / m).toUInt8 []
      return .more
    | b :: rest =>
      match hexVal? b with
      | some x =>
        if d == 4 then return .bad
        v := v * 16 + x
        d := d + 1
        cur := rest
      | none =>
        if d == 0 || stop != some b then return .bad
        let m := 16 ^ d - 1
        return .ok ((v * 255 + m / 2) / m).toUInt8 rest
  return .bad

/-- Continue with `f` after a part that was read. -/
def Res.bind {α β : Type} (r : Res α) (f : α → List UInt8 → Res β) : Res β :=
  match r with
  | .ok a rest => f a rest
  | .more => .more
  | .bad => .bad

/-- A palette index below 16 in one or two decimal digits without a leading zero, then `;`. -/
def index (bs : List UInt8) : Res Nat :=
  let dig (b : UInt8) : Option Nat := if b ≥ 0x30 && b ≤ 0x39 then some (b.toNat - 0x30) else none
  match bs with
  | [] => .more
  | a :: r =>
    match dig a with
    | none => .bad
    | some x =>
      match r with
      | [] => .more
      | 0x3b :: r => .ok x r
      | b :: r =>
        match dig b with
        | none => .bad
        | some y =>
          if x == 0 || x * 10 + y ≥ 16 then .bad
          else (lit [0x3b] r).bind fun _ r => .ok (x * 10 + y) r

/-- The store entry an answer is for: `10;` (0), `11;` (1) or `4;n;` with `n` below 16 (`2 + n`). -/
def entry (bs : List UInt8) : Res Nat :=
  match bs with
  | [] => .more
  | 0x31 :: rest =>  -- `10;` or `11;`
    match rest with
    | [] => .more
    | 0x30 :: r => (lit [0x3b] r).bind fun _ r => .ok 0 r
    | 0x31 :: r => (lit [0x3b] r).bind fun _ r => .ok 1 r
    | _ => .bad
  | 0x34 :: rest => (lit [0x3b] rest).bind fun _ r => (index r).bind fun n r => .ok (2 + n) r
  | _ => .bad

/-- A whole OSC body as a color answer: the store entry and its palette word (alpha `0xFF`). The
result is `.more` when `bs` is a proper prefix of an answer, and `.bad` if not. -/
def parse (bs : List UInt8) : Res (Nat × UInt32) :=
  (entry bs).bind fun i r =>
  (lit [0x72, 0x67, 0x62, 0x3a] r).bind fun _ r =>  -- `rgb:`
  (channel (some 0x2f) r).bind fun red r =>
  (channel (some 0x2f) r).bind fun green r =>
  (channel none r).bind fun blue _ =>
    .ok (i, (red.toUInt32 <<< 24) ||| (green.toUInt32 <<< 16) ||| (blue.toUInt32 <<< 8) ||| 0xFF) []

/-- A terminated OSC body as what the decoder reports: a color answer, or `dropped`. -/
def reply (body : List UInt8) : Reply :=
  if body.length > maxBody then .dropped else
  match parse body with
  | .ok (i, w) _ => .color i w
  | _ => .dropped

/-- True if an OSC body without a terminator can still become a color answer. (If true, the decoder
keeps it across a read timeout.) -/
def isPrefix (body : List UInt8) : Bool :=
  body.length ≤ maxBody && match parse body with
    | .bad => false
    | _ => true

/-! ## The stored colours -/

/-- The colours the terminal answered: 18 palette words, an unanswered entry 0. -/
structure Store where
  /-- The default foreground, the default background, then palette entries 0 to 15. -/
  words : Array UInt32 := Array.replicate entries 0
deriving Repr, BEq, Inhabited

/-- The store with entry `i` set to `w` (an index outside the store changes nothing). -/
def Store.set (s : Store) (i : Nat) (w : UInt32) : Store :=
  if i < s.words.size then { words := s.words.set! i w } else s

/-- How many entries were answered. -/
def Store.known (s : Store) : Nat :=
  s.words.foldl (fun n w => if w &&& 0xFF == 0 then n else n + 1) 0

/-- True if the palette word `w` is an answered color (alpha not 0). -/
def isKnown (w : UInt32) : Bool := w &&& 0xFF != 0

/-! ## The query window -/

/-- The query window as the terminal shell keeps it. -/
structure Window where
  /-- The time when the query was sent (monotonic milliseconds). It is `none` when the query was not
  sent. -/
  sentAt? : Option Nat := none
  /-- True if the window is closed, by the attributes answer or by `limitMs`. -/
  closed : Bool := false
deriving Repr, BEq, Inhabited

/-- True if the window must close at `now`. That is, it is open, and the terminal answered the
attributes request or the time limit passed. -/
def Window.due (w : Window) (now : Nat) (answered : Bool) : Bool :=
  match w.sentAt? with
  | some t => !w.closed && (answered || now ≥ t + limitMs)
  | none => false

/-- How long a quit at `now` waits for the answers that did not come yet, before the terminal goes
back to cooked mode. (In cooked mode, the shell echoes a late answer.) This is the rest of the
window, when the query was sent and the attributes answer did not come. If not, it is 0. -/
def Window.exitWaitMs (w : Window) (now : Nat) (answered : Bool) : Nat :=
  match w.sentAt? with
  | some t => if answered then 0 else t + limitMs - min now (t + limitMs)
  | none => 0

/-- True if IDEiL asks, from the environment. The conditions are:

* both ends are a terminal;
* `IDEIL_TERM_COLORS` is not `off`;
* no terminal multiplexer is between them (`TMUX`, `STY`, or a `TERM` of `screen…` or `tmux…`).

GNU screen does not forward or answer the color queries. The answer of a multiplexer describes its
own idea of the colors, not the colors of the terminal. -/
def wanted (ttyIn ttyOut : Bool) (setting tmux sty term : Option String) : Bool :=
  let t := term.getD ""
  ttyIn && ttyOut && setting != some "off" && tmux.isNone && sty.isNone &&
    !t.startsWith "screen" && !t.startsWith "tmux" && t != "dumb"

end Ideil.Term.ColorQuery
