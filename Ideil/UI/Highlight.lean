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
line changed since (`StaleLines.index?`). -/
def SemLines.forLine (t : SemLines) (n line : Nat) (cur : String) : Array Lex.SemTok :=
  match StaleLines.index? t.text n line cur with
  | some j => t.toks.getD j #[]
  | none => #[]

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
  { c with lex, snap := new, gen := c.gen + 1, dirtyEnd := max dirtyEnd (max (nn - k) spliced),
           valid := if fresh then 0 else min c.valid a, log := c.log.push c.gen on ⟨a, k⟩ }

/-- The change from the text of version `g` (a `gen` this cache had) to `snap`, when the log
still holds every step; `none` otherwise. -/
def diffSince (c : HighlightCache) (g : Nat) : Option LineDiff :=
  c.log.since g c.gen c.snap.size

/-- Make lines `[0, upTo]` valid (clamped to the buffer), re-lexing from `valid` and stopping
early once the lexer state converges with the stored one past `dirtyEnd`. -/
def ensure (c : HighlightCache) (lines : Array String) (upTo : Nat) : HighlightCache := Id.run do
  let c := c.invalidateFrom lines
  let n := lines.size
  if c.valid ≥ n || n == 0 then return { c with lastLexed := 0 }
  let upTo := min upTo (n - 1)
  if c.valid > upTo then return { c with lastLexed := 0 }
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
    if i > upTo then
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
  { forLang lang with gen := c.gen + 1 }

/-- Scanner state at the start of line `l` (exact for `l ≤ valid`). -/
def startState (c : HighlightCache) (l : Nat) : Scan.LineState :=
  c.lex.starts.getD l (Scan.initState c.lang)

/-- The Lean lexer state at the start of line `l` (`Brackets.matchAt`; a fenced `lean` block's
inner state in Markdown; `.normal` elsewhere). -/
def startOfLean (c : HighlightCache) (l : Nat) : Lex.State :=
  (c.startState l).leanState?.getD .normal

/-- Spans of buffer line `l` for drawing, when the frame data is current. -/
def spansFor? (c : HighlightCache) (l : Nat) : Option (Array Lex.Span) :=
  if c.visGen != c.gen || l < c.visFrom then none else c.vis[l - c.visFrom]?

end HighlightCache

end Ideil.UI
