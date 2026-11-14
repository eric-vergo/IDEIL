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

Pure; one `HighlightCache` lives in every `EditorDoc`.

* `lex.starts[i]` is the scanner state at the start of line `i` (`Ideil.Lang.Scan.Cache`, per
  language: `lang`).
  Lines `[0, valid)` have exact end states; the rest is a stale copy kept for early
  convergence: once a re-lexed line's end state equals the stored one *and* the stored chain
  from there on is consistent (`i ≥ dirtyEnd`), every later line is valid again.
* `invalidateFrom` is called by `State.edit` with the old and new lines: it finds the first
  changed line and the common suffix, splices `starts` with `LexCache.insertLines/deleteLines`
  so the unchanged suffix keeps its states, and lowers `valid`.
* `ensure lines upTo` re-lexes `[valid, upTo]` (and stops early on convergence). It first
  re-syncs against `lines` (the same diff), so a buffer changed outside `State.edit` (undo,
  redo, a reload) is still caught; for an unchanged buffer that is one pointer comparison per
  line.
* The frame data (`vis`: spans of the visible rows with the semantic overlay applied, and the
  bracket pair) is filled by `State.prepareFrame`, the only place that lexes; `render` only
  reads it, and ignores it when `visGen ≠ gen` (an edit since the last `prepareFrame`).

Semantic tokens: `SemLines` holds the engine's tokens per line together with the text of each
line they were computed for. A line's tokens are used only while its text is unchanged
(`SemLines.forLine`), with a line-shift fallback for lines moved by an insertion/deletion.

## References

* `docs/plan2/editor.md` section 1: the incremental lexing design.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Lang

/-- Semantic tokens of one document version, per line, with the text they describe. -/
structure SemLines where
  /-- The tokens of each line (index: 0-based line of `text`). -/
  toks : Array (Array Lex.SemTok) := #[]
  /-- Line texts of the version the tokens were computed for (`toks.size` entries). -/
  text : Array String := #[]
  /-- The document version the tokens describe. -/
  version : Nat := 0
  /-- The whole file was elaborated, so the tokens cover all of it. -/
  complete : Bool := false
deriving Inhabited

/-- The index into `text` (the line texts an engine answer was computed for) of current line
`line` (text `cur`, `n` lines in the buffer), or none when the line changed since. A line whose
text differs is tried at its shifted index when the line count changed by `k` (lines below an
insertion/deletion). Shared by `SemLines.forLine` and `UIDeclStatuses.atLine`. -/
def StaleLines.index? (text : Array String) (n line : Nat) (cur : String) : Option Nat :=
  if text[line]? == some cur then some line else
  if n == text.size then none else
  let j : Int := Int.ofNat line - (Int.ofNat n - Int.ofNat text.size)
  if j < 0 then none else
  let j := j.toNat
  if text[j]? == some cur then some j else none

/-- The tokens for current line `line` (text `cur`, `n` lines in the buffer), or none when the
line changed since (`StaleLines.index?`). None either on a line too long to tokenise
(`Ideil.Core.Text.tooLongToLex`): it is drawn in the text colour, so that laying a long line's
tokens over its spans never costs a frame. -/
def SemLines.forLine (t : SemLines) (n line : Nat) (cur : String) : Array Lex.SemTok :=
  if Ideil.Core.Text.tooLongToLex cur then #[] else
  match StaleLines.index? t.text n line cur with
  | some j => t.toks.getD j #[]
  | none => #[]

/-- How much a frame lexes itself, and how it shows lines past the exact states. The defaults are
the editor's; tests make them small to reach the guessed window and the catch-up in small texts. -/
structure FarLex where
  /-- At most this many lines past the exact states are lexed by one frame; lines farther down are
  shown from a guessed window while a task lexes the rest (`HighlightCache.view`). -/
  budget : Nat := 1000
  /-- A guessed window starts this many lines above the first line it must show, from the
  language's first state, so that a comment or string opened above it is seen. -/
  lookback : Nat := 1000
  /-- The math spans' guessed window starts this many lines above the first line it must show
  (a display block or a fence in a comment rarely spans more). -/
  mathLookback : Nat := 200
  /-- A window that would grow past this many lines is started again from a new guess. -/
  windowMax : Nat := 4000
deriving Repr, BEq, Inhabited

/-- A document's syntax-highlight state: the scanner states per line, which of them are exact,
and the frame data `State.prepareFrame` fills. -/
structure HighlightCache where
  /-- Per-language scanner states at each line's start (`Ideil.Lang.Scan.Cache`). -/
  lex : Scan.Cache := {}
  /-- Lines `[0, valid)` have exact end states (`lex.starts[0..valid]` are exact). -/
  valid : Nat := 0
  /-- Convergence is allowed only at a line `≥ dirtyEnd` (the stored chain is consistent
  from there on). -/
  dirtyEnd : Nat := 0
  /-- The lines `lex` describes (for the diff in `invalidateFrom` / `ensure`). -/
  snap : Array String := #[]
  /-- Bumped by every change of `snap`. -/
  gen : Nat := 0
  /-- Frame data (`State.prepareFrame`): the first line `vis` holds. -/
  visFrom : Nat := 0
  /-- Frame data: the spans of lines `[visFrom, visFrom + vis.size)`, with the semantic overlay
  applied. -/
  vis : Array (Array Lex.Span) := #[]
  /-- `gen` when `vis` was computed. -/
  visGen : Nat := 0
  /-- Matching bracket pair at the cursor, for `bracketKey = (gen, cursor)`. -/
  bracket? : Option (Pos × Pos) := none
  /-- The `(gen, cursor)` `bracket?` was computed for. -/
  bracketKey : Option (Nat × Pos) := none
  /-- Lines lexed by the last `ensure` (tests, profiling). -/
  lastLexed : Nat := 0
  /-- The language `lex` was scanned with (`State.prepareFrame` resets the cache
  when the document's language changes). -/
  lang : Lang := .lean
  /-- The last changes of `snap`, under the `gen` each started from: the per-line caches that
  follow this one (the math spans, the scan for invisible characters) get the change since their
  own version from here (`diffSince`) instead of comparing every line again. -/
  log : LineLog := {}
  /-- How much a frame lexes itself (`FarLex`). -/
  far : FarLex := {}
  /-- The guessed window's first line: `prov[i]` is the start state of line `provFrom + i`. -/
  provFrom : Nat := 0
  /-- The guessed window: the start states of lines `[provFrom, provFrom + prov.size)`, lexed over
  the current text (`snap`) from the language's first state at `provFrom`, a guess (`view`). Cut
  by every change at or above its lines, so it never holds a state of an earlier text. -/
  prov : Array Scan.LineState := #[]
  /-- The last frame needed lines past the exact states (it showed some from the guessed window,
  or the math spans lag): the shell asks for the catch-up (`Ideil.UI.LexAhead`). -/
  wants : Bool := false
deriving Inhabited

namespace HighlightCache

/-- The cache now describes `new` (it described `c.snap`): the first changed line `a`, the
common suffix `k` (`LineDiff.of`, or `diff?` when the caller knows the change from `c.snap` to
`new`), then a splice so new line `j > a` keeps old line `j - delta`'s state. The change is logged
under the old `gen` (`log`). -/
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

/-- The change from the text of version `g` (a `gen` this cache had) to `snap`, when the log
still holds every step; `none` otherwise. -/
def diffSince (c : HighlightCache) (g : Nat) : Option LineDiff :=
  c.log.since g c.gen c.snap.size

/-- Make lines `[0, upTo]` valid (clamped to the buffer), re-lexing from `valid` and stopping
early once the lexer state converges with the stored one past `dirtyEnd`. At most `budget` lines
are lexed (all by default); a frame passes `far.budget`, and lexes nothing when `upTo` and every
line where the states could converge are beyond it (the guessed window and the catch-up task show
those lines). -/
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

/-- A fresh cache for `lang`. -/
def forLang (lang : Lang) : HighlightCache := { lang, lex := { starts := #[Scan.initState lang] } }

/-- `c` started over for `lang` (`forLang`), its `gen` carried on: a version number is never used
for two texts, so a cache that follows this one (`diffSince`) is never handed a wrong change. -/
def reset (c : HighlightCache) (lang : Lang) : HighlightCache :=
  { forLang lang with gen := c.gen + 1, far := c.far }

/-- Scanner state at the start of line `l`: exact for `l ≤ valid`; past it the guessed window's
when it covers the line, else the stored one (left from an earlier text). -/
def startState (c : HighlightCache) (l : Nat) : Scan.LineState :=
  if l ≤ c.valid then c.lex.starts.getD l (Scan.initState c.lang)
  else if c.provFrom ≤ l && l < c.provFrom + c.prov.size then c.prov[l - c.provFrom]!
  else c.lex.starts.getD l (Scan.initState c.lang)

/-- Whether line `l`'s start state is exact (not a guess). -/
def exactAt (c : HighlightCache) (l : Nat) : Bool := l ≤ c.valid

/-- Start states for the lines `[first, stop)` of `lines` (the text the cache describes, after
`ensure`): nothing to do when they are all exact; otherwise the guessed window is made to cover
the lines past `valid`, extended from its last state when it already starts above them and ends
at most `far.lookback` lines above, else lexed anew from the language's first state `far.lookback`
lines above them (from the exact state at `valid` when that is nearer). The lines lexed are
counted in `lastLexed`. -/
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

/-- `ensure` and `view` for one line `l` within `far.budget`: its start state is then the best the
cache can give without lexing far (`startState`), for the reducer's checks at the caret. -/
def near (c : HighlightCache) (lines : Array String) (l : Nat) : HighlightCache :=
  (c.ensure lines l c.far.budget).view lines l (l + 1)

/-- The cache with the exact states of `a`, a cache of the same text that lexed further (the
catch-up task's answer): the guessed window goes, and the bracket pair is found again. -/
def adopt (c a : HighlightCache) : HighlightCache :=
  { c with lex := a.lex, valid := a.valid, dirtyEnd := a.dirtyEnd, prov := #[], provFrom := 0,
           bracketKey := none, wants := false }

/-- The Lean lexer state at the start of line `l` (`Brackets.matchAt`; a fenced `lean` block's
inner state in Markdown; `.normal` elsewhere). -/
def startOfLean (c : HighlightCache) (l : Nat) : Lex.State :=
  (c.startState l).leanState?.getD .normal

/-- Spans of buffer line `l` for drawing, when the frame data is current. -/
def spansFor? (c : HighlightCache) (l : Nat) : Option (Array Lex.Span) :=
  if c.visGen != c.gen || l < c.visFrom then none else c.vis[l - c.visFrom]?

end HighlightCache

end Ideil.UI
