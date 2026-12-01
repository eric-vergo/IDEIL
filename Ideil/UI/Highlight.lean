/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Core.LineDiff
import Ideil.Lang.Lex
import Ideil.Lang.Scan
import Ideil.Edit.Brackets

/-!
# Syntax-highlight cache

Pure. Each `EditorDoc` has one `HighlightCache`.

* `lex.starts[i]` is the scanner state at the start of line `i` (`Ideil.Lang.Scan.Cache`, for each
  language: `lang`). Lines `[0, valid)` have exact end states. The rest is a stale copy kept for
  early convergence. Each later line is valid again when both of these are true:
  * the end state of a line lexed again is equal to the stored one;
  * the stored chain from there on is consistent (`i ≥ dirtyEnd`).
* `State.edit` calls `invalidateFrom` with the old and new lines. It finds the first changed line
  and the common suffix. It splices `starts` with `LexCache.insertLines/deleteLines`, so the
  unchanged suffix keeps its states, and it lowers `valid`.
* `ensure lines upTo` lexes `[valid, upTo]` again (and stops early on convergence). It first
  compares against `lines` again (the same diff), so it finds a buffer that changed outside
  `State.edit` (undo, redo, a reload). For an unchanged buffer, that is one pointer comparison for
  each line.
* `State.prepareFrame` fills the frame data (`vis`: the spans of the visible rows with the
  semantic overlay applied, and the bracket pair). It is the only place that lexes. `render` only
  reads the frame data, and ignores it when `visGen ≠ gen` (an edit after the last
  `prepareFrame`).

Semantic tokens: `SemLines` holds the tokens of the engine for each line, with the text of each
line for which they were calculated. IDEiL uses the tokens of a line only while its text is
unchanged (`SemLines.forLine`). There is a line-shift fallback for lines that an insertion or
deletion moved.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Lang

/-- The semantic tokens of one document version, for each line, with the text that they describe.
-/
structure SemLines where
  /-- The tokens of each line (index: 0-based line of `text`). -/
  toks : Array (Array Lex.SemTok) := #[]
  /-- The line texts of the version for which the tokens were calculated (`toks.size` entries). -/
  text : Array String := #[]
  /-- The document version that the tokens describe. -/
  version : Nat := 0
  /-- True if the full file was elaborated, so that the tokens cover all of it. -/
  complete : Bool := false
deriving Inhabited

/-- The index into `text` (the line texts for which an engine answer was calculated) of current
line `line` (text `cur`, `n` lines in the buffer). It is none when the line changed after that. If
the line count changed by `k` (lines below an insertion or deletion), a line whose text is
different is tried at its shifted index. `SemLines.forLine` and `UIDeclStatuses.atLine` both use
it. -/
def StaleLines.index? (text : Array String) (n line : Nat) (cur : String) : Option Nat :=
  if text[line]? == some cur then some line else
  if n == text.size then none else
  let j : Int := Int.ofNat line - (Int.ofNat n - Int.ofNat text.size)
  if j < 0 then none else
  let j := j.toNat
  if text[j]? == some cur then some j else none

/-- The tokens for current line `line` (text `cur`, `n` lines in the buffer). There are none when
the line changed after that (`StaleLines.index?`). There are also none on a line that is too long
to tokenize (`Ideil.Core.Text.tooLongToLex`). Such a line is drawn in the text color, so the tokens
of a long line laid over its spans never cost a frame. -/
def SemLines.forLine (t : SemLines) (n line : Nat) (cur : String) : Array Lex.SemTok :=
  if Ideil.Core.Text.tooLongToLex cur then #[] else
  match StaleLines.index? t.text n line cur with
  | some j => t.toks.getD j #[]
  | none => #[]

/-- How much a frame lexes itself, and how it shows lines past the exact states. The defaults are
those of the editor. Tests make them small to get to the guessed window and the catch-up in small
texts. -/
structure FarLex where
  /-- One frame lexes at most this number of lines past the exact states. Lines farther down are
  shown from a guessed window while a task lexes the rest (`HighlightCache.view`). -/
  budget : Nat := 1000
  /-- A guessed window starts this number of lines above the first line that it must show, from the
  first state of the language. Thus it sees a comment or string opened above it. -/
  lookback : Nat := 1000
  /-- The guessed window of the math spans starts this number of lines above the first line that it
  must show. A display block or a fence in a comment rarely spans more. -/
  mathLookback : Nat := 200
  /-- A window that becomes larger than this number of lines starts again from a new guess. -/
  windowMax : Nat := 4000
deriving Repr, BEq, Inhabited

/-- The syntax-highlight state of a document: the scanner states for each line, which of them are
exact, and the frame data that `State.prepareFrame` fills. -/
structure HighlightCache where
  /-- The scanner states for each language at the start of each line (`Ideil.Lang.Scan.Cache`). -/
  lex : Scan.Cache := {}
  /-- Lines `[0, valid)` have exact end states (`lex.starts[0..valid]` are exact). -/
  valid : Nat := 0
  /-- Convergence is permitted only at a line `≥ dirtyEnd` (the stored chain is consistent from
  there on). -/
  dirtyEnd : Nat := 0
  /-- The lines that `lex` describes (for the diff in `invalidateFrom` and `ensure`). -/
  snap : Array String := #[]
  /-- Each change of `snap` increments it. -/
  gen : Nat := 0
  /-- Frame data (`State.prepareFrame`): the first line that `vis` holds. -/
  visFrom : Nat := 0
  /-- Frame data: the spans of lines `[visFrom, visFrom + vis.size)`, with the semantic overlay
  applied. -/
  vis : Array (Array Lex.Span) := #[]
  /-- `gen` when `vis` was calculated. -/
  visGen : Nat := 0
  /-- The matching bracket pair at the cursor, for `bracketKey = (gen, cursor)`. -/
  bracket? : Option (Pos × Pos) := none
  /-- The `(gen, cursor)` for which `bracket?` was calculated. -/
  bracketKey : Option (Nat × Pos) := none
  /-- The lines that the last `ensure` lexed (tests, profiling). -/
  lastLexed : Nat := 0
  /-- The language with which `lex` was scanned. `State.prepareFrame` resets the cache when the
  language of the document changes. -/
  lang : Lang := .lean
  /-- The last changes of `snap`, under the `gen` that each started from. The per-line caches that
  follow this one (the math spans, the scan for invisible characters) get the change after their
  own version from here (`diffSince`). They do not compare each line again. -/
  log : LineLog := {}
  /-- How much a frame lexes itself (`FarLex`). -/
  far : FarLex := {}
  /-- The first line of the guessed window: `prov[i]` is the start state of line `provFrom + i`. -/
  provFrom : Nat := 0
  /-- The guessed window: the start states of lines `[provFrom, provFrom + prov.size)`. They are
  lexed over the current text (`snap`) from the first state of the language at `provFrom`, as a
  guess (`view`). Each change at or above its lines cuts it, so it never holds a state of an
  earlier text. -/
  prov : Array Scan.LineState := #[]
  /-- True if the last frame needed lines past the exact states (it showed some from the guessed
  window, or the math spans are behind). Then the shell asks for the catch-up (`Ideil.UI.LexAhead`).
  -/
  wants : Bool := false
deriving Inhabited

namespace HighlightCache

/-- The cache now describes `new` (it described `c.snap`). The function finds the first changed line
`a` and the common suffix `k`. It uses `LineDiff.of`, or `diff?` when the caller knows the change
from `c.snap` to `new`. Then it splices, so new line `j > a` keeps the state of old line `j -
delta`. The change goes into the log under the old `gen` (`log`). -/
def invalidateFrom (c : HighlightCache) (new : Array String) (diff? : Option LineDiff := none) :
    HighlightCache := Id.run do
  let old := c.snap
  let on := old.size
  let nn := new.size
  let m := min on nn
  -- (the frame's call hands the text this cache already describes: the same array)
  if diff?.isNone && sameLines old new then return { c with snap := new }
  let ⟨a, k⟩ := diff?.getD (LineDiff.of old new)
  if a == m && on == nn then return { c with snap := new }
  let lex := if c.lex.starts.size != on + 1 then
      -- a cache that never described `old` (should not happen): start over
      ({ starts := #[Scan.initState c.lang] } : Scan.Cache).insertLines 0 nn
    else if nn > on then c.lex.insertLines a (nn - on)
    else if nn < on then c.lex.deleteLines a (on - nn)
    else c.lex
  let fresh := c.lex.starts.size != on + 1
  let dirtyEnd :=
    if fresh then nn
    else if c.dirtyEnd > on - k then c.dirtyEnd + nn - on
    else nn - k
  -- the stored chain is consistent from the first line after the splice: the state of line
  -- `a + 1 + inserted` on (index `a` keeps the prefix's state, which an earlier edit's lower
  -- `valid` may reach first)
  let spliced := min nn (a + 1 + (nn - on))
  -- the guessed window keeps the states of the lines down to the first changed one (each depends
  -- only on the lines above it)
  let prov := if fresh || a < c.provFrom then #[] else
    c.prov.extract 0 (min c.prov.size (a - c.provFrom + 1))
  { c with lex, snap := new, gen := c.gen + 1, dirtyEnd := max dirtyEnd (max (nn - k) spliced),
           valid := if fresh then 0 else min c.valid a, log := c.log.push c.gen on ⟨a, k⟩, prov }

/-- The change from the text of version `g` (a `gen` that this cache had) to `snap`, when the log
still holds each step. Else `none`. -/
def diffSince (c : HighlightCache) (g : Nat) : Option LineDiff :=
  c.log.since g c.gen c.snap.size

/-- Makes lines `[0, upTo]` valid (clamped to the buffer). It lexes again from `valid`, and stops
early when the lexer state converges with the stored one past `dirtyEnd`. It lexes at most
`budget` lines (all by default). A frame gives `far.budget`. The frame lexes nothing when `upTo`
and each line where the states can converge are past the budget. The guessed window and the
catch-up task show those lines. -/
def ensure (c : HighlightCache) (lines : Array String) (upTo : Nat)
    (budget : Nat := lines.size + 1) : HighlightCache := Id.run do
  let c := c.invalidateFrom lines
  let n := lines.size
  if c.valid ≥ n || n == 0 then return { c with lastLexed := 0 }
  let upTo := min upTo (n - 1)
  if c.valid > upTo then return { c with lastLexed := 0 }
  -- out of reach: neither `upTo` nor a line where the states may converge within the budget
  if upTo ≥ c.valid + budget && c.dirtyEnd > c.valid + budget then
    return { c with lastLexed := 0 }
  let mut starts := c.lex.starts
  let c := { c with lex := {} }  -- (`starts` unshared, so it is written in place)
  let mut i := c.valid
  let mut valid := c.valid
  let mut dirtyEnd := c.dirtyEnd
  let mut count := 0
  while i < n do
    let e := (Scan.scanLine c.lang starts[i]! lines[i]!).2
    count := count + 1
    let same := starts[i+1]! == e
    -- written only when it changed (the array is shared with earlier states in the GUI, so a
    -- write copies it; typing rarely changes a line's end state)
    if !same then starts := starts.set! (i+1) e
    i := i + 1
    if same && i ≥ dirtyEnd then
      valid := n; dirtyEnd := 0; break
    if i > upTo || count ≥ budget then
      valid := i
      -- the stored chain is broken between line `i` (fresh start) and `i + 1` (stale)
      dirtyEnd := max dirtyEnd (i + 1)
      break
  if i ≥ n then valid := n; dirtyEnd := 0
  return { c with lex := { starts }, valid, dirtyEnd, lastLexed := count }

/-- A new cache for `lang`. -/
def forLang (lang : Lang) : HighlightCache := { lang, lex := { starts := #[Scan.initState lang] } }

/-- `c` started again for `lang` (`forLang`), with its `gen` kept. A version number is never used
for two texts, so a cache that follows this one (`diffSince`) never gets a wrong change. -/
def reset (c : HighlightCache) (lang : Lang) : HighlightCache :=
  { forLang lang with gen := c.gen + 1, far := c.far }

/-- The scanner state at the start of line `l`. It is exact for `l ≤ valid`. Past `valid`, it is
the state of the guessed window when the window covers the line, else the stored state (left from
an earlier text). -/
def startState (c : HighlightCache) (l : Nat) : Scan.LineState :=
  if l ≤ c.valid then c.lex.starts.getD l (Scan.initState c.lang)
  else if c.provFrom ≤ l && l < c.provFrom + c.prov.size then c.prov[l - c.provFrom]!
  else c.lex.starts.getD l (Scan.initState c.lang)

/-- True if the start state of line `l` is exact (not a guess). -/
def exactAt (c : HighlightCache) (l : Nat) : Bool := l ≤ c.valid

/-- The start states for the lines `[first, stop)` of `lines` (the text that the cache describes,
after `ensure`). There is nothing to do when they are all exact. Else the function makes the
guessed window cover the lines past `valid`:

* if the window already starts above them and ends at most `far.lookback` lines above them, it
  extends the window from its last state;
* else it lexes the window again from the first state of the language, `far.lookback` lines above
  them. When the exact state at `valid` is nearer, it starts from that state.

`lastLexed` counts the lexed lines. -/
def view (c : HighlightCache) (lines : Array String) (first stop : Nat) : HighlightCache :=
    Id.run do
  let stop := min stop lines.size
  if stop == 0 || stop - 1 ≤ c.valid then return c
  let need := max first (c.valid + 1)
  let wEnd := c.provFrom + c.prov.size
  if !c.prov.isEmpty && c.provFrom ≤ need && stop ≤ wEnd then return c
  let extend := !c.prov.isEmpty && c.provFrom ≤ need && need ≤ wEnd + c.far.lookback &&
    stop - c.provFrom ≤ c.far.windowMax
  let (w0, prov) :=
    if extend then (c.provFrom, c.prov)
    else if need ≤ c.valid + c.far.lookback then (c.valid, #[c.startState c.valid])
    else (need - c.far.lookback, #[Scan.initState c.lang])
  let c := { c with prov := #[] }  -- (`prov` unshared, so it is pushed to in place)
  let mut prov := prov
  let mut i := w0 + prov.size - 1
  let mut count := 0
  while i + 1 < stop do
    prov := prov.push (Scan.scanLine c.lang prov.back! lines[i]!).2
    i := i + 1
    count := count + 1
  return { c with provFrom := w0, prov, lastLexed := c.lastLexed + count }

/-- `ensure` and `view` for one line `l` in `far.budget`. Its start state is then the best that the
cache can give without a far lex (`startState`). The checks of the reducer at the caret use it. -/
def near (c : HighlightCache) (lines : Array String) (l : Nat) : HighlightCache :=
  (c.ensure lines l c.far.budget).view lines l (l + 1)

/-- The cache with the exact states of `a`, a cache of the same text that lexed farther (the answer
of the catch-up task). The guessed window goes, and the function finds the bracket pair again. -/
def adopt (c a : HighlightCache) : HighlightCache :=
  { c with lex := a.lex, valid := a.valid, dirtyEnd := a.dirtyEnd, prov := #[], provFrom := 0,
           bracketKey := none, wants := false }

/-- The Lean lexer state at the start of line `l` (`Brackets.matchAt`). In Markdown, it is the inner
state of a fenced `lean` block. Elsewhere, it is `.normal`. -/
def startOfLean (c : HighlightCache) (l : Nat) : Lex.State :=
  (c.startState l).leanState?.getD .normal

/-- The spans of buffer line `l` for the drawing, when the frame data is current. -/
def spansFor? (c : HighlightCache) (l : Nat) : Option (Array Lex.Span) :=
  if c.visGen != c.gen || l < c.visFrom then none else c.vis[l - c.visFrom]?

end HighlightCache

end Ideil.UI
