# Provable properties of IDEiL's own code

Research document of round 7, exploration agent C (robustness), 2026-11-12, main `fb090bb9`.
What can be stated and proved in Lean about the code IDEiL runs, ranked by value and
tractability; what blocks proofs today (with counts); the refactors that unblock them; where the
proofs live; how they reach the manual; a first tranche for one round. Calibrated by a proof
spike: [`c/proofs/IdeilProofs.lean`](c/proofs/IdeilProofs.lean), a separate Lake package that
`require`s IDEiL by path and proves facts about the unchanged definitions the app runs.

## Summary for the owner

- **The spike worked, and it was cheap.** Eight theorems about the definitions the app runs, no
  `sorry`, only the standard axioms (`propext`, `Classical.choice`, `Quot.sound`), 104 lines,
  builds in under a second, about 25 minutes of agent time including the failed attempts:
  - undo right after `record` returns exactly the recorded buffer; redo right after undo returns
    the buffer that was current; the history never holds more than `max limit 1` snapshots;
  - a clamped cursor is on a line of the buffer; clamping is idempotent;
  - **the site server's `resolvePath` never yields a `..` segment, for any request target** — a
    security property as a theorem, about the very function `Serve.respond` calls.
- **What blocks most of the rest is loops, not IO.** IDEiL has **74 `partial def`** and **195
  `while` / `repeat` loops in 66 files**; a `while` in `Id.run do` compiles to `Loop.forIn`, which
  is itself `partial`, so the logic inside cannot be unfolded in a proof. The lexers (59 loops in
  `Ideil/Lang`), the regex engine (7 partial parser functions, 6 loops in the VM), the reducer's
  helpers (77 loops in `Ideil/UI`) are written this way. Pure code is otherwise plentiful: 31 files
  of `Ideil/Core`, `Lang`, `Edit` use no `IO` at all.
- **IO entanglement is limited and well placed**: 100 `@[extern]` declarations (66 of them the
  raylib backend, 18 `Rt/IO`), **0 `implemented_by`**, 0 `panic!`. The request parsing and path
  resolution of the server, the buffer, undo, lexers, the regex compiler and VM, Markdown, the VT
  emulator, layout and the reducer are pure functions already. The trusted base of any theorem is
  Lean's kernel, the compiler (the theorem is about the definition, the binary is what the
  compiler made of it), and `String` / `Array` primitives with `@[extern]` implementations in the
  runtime.
- **A first tranche fits one round**: about 25–35 theorems (§4) — buffer invariants for every
  edit, the full undo / redo laws, server containment over a file-system model, the two source-link
  guards, percent-encoding and the JS string escaper as round trips, `Rect` hit-testing — with
  three small refactors (loops to structural recursion in four functions).

### Top three recommendations

1. **Create `proofs/` as its own Lake package** (as the spike), built and checked by a `qa.sh`
   stage (`lake build` there, ~seconds), never imported by the app, so the app gains no Mathlib
   (and the proofs may use Batteries or Mathlib if a tranche needs them, without the app's build
   seeing it).
2. **Prove the security properties first** (server containment, `lean:source` / `ideil:source`
   inside the project, the escaper): highest value per line, and they turn SECURITY's fixes into
   guarantees. The containment proof needs `respond` to take its file system as a parameter (a
   record of `stat` / `realpath` / `read`), so a model can stand in for the disk.
3. **Adopt one rule for new pure code**: loops over a known range as `for … in [a:b]` or
   structural recursion with `termination_by`, not `while`; then convert the lexers' and the
   regex VM's loops when they are touched. This is what makes the high-value properties (lexer
   spans partition the line, the regex VM agrees with a declarative semantics in linear steps)
   reachable in a later round.

## 1. Candidates, ranked

Value: what a failure would cost (security, data loss, visible wrongness) and how hard it is to
test exhaustively. Tractability: from the spike and the code's shape today. Effort in agent-hours.

| # | Property | Code | Value | Tractability today | Effort | Blocker |
|---|---|---|---|---|---|---|
| 1 | **Server never serves a path outside its root** | `Serve.resolvePath` (done: no `..`), `respond` | security | `resolvePath` part **proved**; containment needs a file-system model | 3–5 h | `respond` calls `stat` / `readBytes` directly; symlinks (SECURITY S-2) — the theorem is only true after the realpath fix |
| 2 | **`lean:source` / `ideil:source` stay in the project / source tree** | `BlueprintAnchors.sourceRelOk`, `resolveSource`, `OwnSource.relOk`, `resolve`, `within` | security | pure guards easy; the realpath part over a model | 2–4 h | same model as 1 |
| 3 | **Undo / redo laws**: undo∘record = recorded; redo∘undo = current; undo∘redo = undone; history bounds; grouping never loses the first snapshot | `Core/Undo.lean` | data loss | **3 of 5 proved** | 1–2 h | none (structural code) |
| 4 | **Buffer invariant**: every edit keeps `lines.size ≥ 1`; `cur` always in range; `insertText t` then `deleteRange` over it restores the buffer | `Core/Buffer.lean` | data loss / crash | clamp part **proved**; edits need `Array.extract`/`set!` lemmas (core has them) and `String.splitOn` facts (weak in core) | 4–8 h | `splitOn` lemmas (Batteries) for `ofString`/`insertText` |
| 5 | `Buffer.ofString ∘ toString = id` (on the invariant), `toString ∘ ofString = id` | `Core/Buffer.lean` | correctness of save / load | `intercalate` / `splitOn` round trip | 3–6 h | `String.splitOn` lemmas; likely Batteries |
| 6 | **Percent-encoding round trip**: `percentDecode (encodeSegment s) = some s` (the fuzz oracle, which passed 20,000 cases) | `Core/Url.lean`, `Serve.encodeSegment` | correctness | UTF-8 encode / decode lemmas | 4–8 h | `String.fromUTF8?` / `toUTF8` lemmas in core are partial; `percentDecode` is one `while` loop (`Core/Url.lean:21`): rewrite as recursion on the character list first |
| 7 | **The JS string escaper is safe**: `jsStr s` is a JS string literal whose value is `s` and contains no raw `"`, `\`, newline, `<` | `RunBlueprintFresh.jsStr` | security (script injection into the page) | a fold over `toList`: easy for the "no raw char" half; the "value is `s`" half needs a small JS-literal semantics | 2–3 h | none for the first half |
| 8 | **Hit equals paint** for the cell views: the rectangle a press hits is the one the frame drew | `UI/VM/Hit.lean`, `CellHit` | visible wrongness (clicks one row off) | `Rect.contains` facts easy; the frame-wide statement needs the view-model build to be a function of one record | 6–12 h | the B5 view-model unification was stopped after its pilot; only the pilot surfaces (find bar, key reference) have one record |
| 9 | **Layout rectangles tile the window without overlap** | `layout`, `UI/Layout/*`, `PxFrame` | visible wrongness | statement easy, proof long (many cases: sidebar, infoview, panel, two groups, chrome) | 8–16 h | `layout` is large and uses `min`/`-` on `Nat` everywhere; `omega` handles each case, the case split is the work |
| 10 | **Display map round trip**: `toBuffer (toDisplay c) = c` on text segments; monotone | `UI/DisplayMap.lean` | caret placement with math concealment | `for` loops over arrays (provable with `Array.forIn` lemmas) | 4–6 h | `Id.run do` + `for` reasoning is verbose; rewrite as folds |
| 11 | **Reducer never yields an out-of-range cursor or selection** | `UI/Reduce.lean` and the `Run*` modules | crash / wrong edit | follows from 4 if every reducer path goes through `Buffer` operations; but 77 loops in `Ideil/UI` and the size of the state make a whole-reducer theorem a project | 20+ h | size; partial helpers |
| 12 | **Lexers total, spans in bounds, ordered, partitioning the line** (with the gaps typed as whitespace) | `Lang/Lex.lean` and the six other lexers | visible wrongness | statement clear (the fuzz oracle); 59 `while` loops in `Ideil/Lang` | 10–20 h after refactor | `while` → structural recursion on the remaining input |
| 13 | **Regex VM agrees with a declarative semantics; steps ≤ k · |prog| · |input|** | `Core/Regex.lean` | correctness of find / replace; the linear bound is a DoS guarantee | the classic Pike VM proof is known but long; 7 `partial` parser functions and 6 VM loops | 30+ h | partial parser (refactor to fuel or well-founded recursion on the remaining input), VM loops |
| 14 | parse ∘ print = id for session, UI config, theme files | `UI/SessionText`, `UI/Config`, `UI/ThemeSpec`, `Core/KeyValue` | data loss of settings | `splitOn "\n"` / `splitOn "="` round trips | 4–8 h each | `splitOn` lemmas |
| 15 | LSP framing: `parse (frame m) = m`, any chunking gives the same messages | `Engine/Client.lean` | engine reliability | the decoder is interleaved with IO (`readLspBody`) | 6–10 h after refactor | split a pure `Framer` state machine out of the reader |
| 16 | VT emulator: chunked feed = whole feed (the fuzz oracle), cursor always in the grid | `Term/Vt.lean` | terminal correctness | no `partial`, 2 loops; but a large state machine | 15–25 h | size |
| 17 | `Ignore.globName` (after the linear rewrite) agrees with the old definition | `Project/Ignore.lean` | DoS fix correctness | both small; old one is `partial` | 3–5 h | old definition `partial`: state it on a fuel version |

## 2. What blocks proofs today, with numbers

| Blocker | Count (code, today) | Where it hurts | Remedy |
|---|---|---|---|
| `partial def` (opaque to proofs: only the type is known) | **74** in `Ideil/` + `IdeilGui/` (Core 7, Lang 4, Edit 0, Term 1, UI 15, Project 12, Engine 19, Rt 15, IdeilGui 1) | regex parser (7), header scanners, tree walkers, IO loops (harmless there) | in pure code: `termination_by` on the input's remaining length, or fuel with a lemma that the fuel suffices |
| `while` / `repeat` in `Id.run do` (compiled through `Loop.forIn`, which is `partial`) | **195 in 66 files** (Lang 59, UI 77, Engine 22, Core 11, Edit 8, Rt 6, IdeilGui 6, Project 4, Term 2) | lexers, regex VM, Markdown, `DisplayMap.ViewRows.build` | `for … in [a:b]` (provable via `Std.Range` lemmas) or a recursive helper |
| IO entanglement | pure logic inside IO in: `Serve.respond` (file access), `Client.readLspBody` (framing), `Setup.computeOleanPath`, `BlueprintAnchors.resolveSource` | security theorems 1–2, framing 15 | pass a capability record (`stat`, `realpath`, `read`, `listDir`) as a parameter; the IO instance is the real one, proofs use a model |
| `@[extern]` / `implemented_by` trust | **100** `@[extern]` (raylib 66, `Rt/IO` 18, `Term/Raw` 5, `Rt/Signal` 4, `Rt/Pty` 4, `Rt/Net` 2, interpreter 1), **0** `implemented_by` | none of the candidates above call them; they are the IO boundary | state theorems about the pure layer only; the extern layer is trusted, small and listed (`docs/PURITY.md`) |
| `String` / `UInt` internals | `String` operations everywhere (`splitOn`, `toList`, `intercalate`, UTF-8 positions); `UInt32` packing in `IdeilGui/Mouse`, `Keys` | 4, 5, 6, 14 | Batteries / Mathlib have more `List`/`String` lemmas than core; for byte-level work prefer `List Char` / `ByteArray` with `toList` lemmas; `bv_decide` for the `UInt32` bit packing (decode ∘ encode of mouse / key words is a good `bv_decide` target) |
| `Nat` subtraction and `min` | ubiquitous in layout and clamping | 9, 11 | `omega` handles them (the spike's clamp proofs are one `omega` each) |
| Size | `Ideil/UI`: 166 files, 43,193 lines | 8, 9, 11 | prove properties of the small kernels the big code calls (`Rect`, `Buffer`, `clamp`, `stepBy`, `wheelPts`), not of the reducer as a whole |

## 3. Where proofs live, and how they surface

- **Package**: `proofs/` at the repository root (the spike's `docs/research/round7/c/proofs/` is
  its prototype): `lakefile.lean` with `require ideil from ".."`, one library `IdeilProofs` with a
  module per IDEiL module (`IdeilProofs/Core/Undo.lean` proves facts about `Ideil.Core.Undo`).
  The app's `lakefile.lean` does not know it exists; `qa.sh` gets a `proofs` stage (`lake build`
  in `proofs/`, plus `#print axioms` for every theorem compared with an allow-list: the standard
  three, never `sorryAx`, never `Lean.ofReduceBool` unless a theorem is marked as using
  `native_decide`).
- **Mathlib**: not needed for the first tranche (the spike used core only). If a later tranche
  wants it, it is the proofs package's dependency, not the app's; the cost is the proofs
  package's own Mathlib cache (gigabytes; the first build on the hotspot is not possible).
- **Stability**: a theorem breaks when the definition it is about changes — that is the point.
  The stage fails with the theorem's name; the author fixes the proof or, if the behaviour change
  is intended, the statement, in the same commit.
- **Manual**: a generated chapter "Proved properties" (as the Key Reference is generated): one
  section per IDEiL module with each theorem's statement and docstring (`{docstring}` of the
  theorem from the proofs package, which the manual can import because it is a separate package
  with no `main`), and on each module's API page a line "Properties proved: …" linking there. The
  docs ↔ code tie (DOCS-CODE-PROVENANCE-BUILDS) then covers the proofs too: the build identity
  names the source hash the theorems were checked against.

## 4. A first tranche for one round

| Group | Theorems | Refactor needed | Effort |
|---|---|---|---|
| Undo | the 3 proved + undo∘redo, grouping keeps the group's first snapshot, `keepWithin` keeps a prefix | none | 2 h |
| Buffer | invariant `lines.size ≥ 1` kept by `insertInline`, `insertNewline`, `insertText`, `backspace`, `delete`, `deleteRange`, `setCursor`, movement; `cur` in range; `deleteRange` after `insertText` restores the lines (single-line case first) | none for most; `splitOn` facts for `insertText` | 6–8 h |
| Server | `resolvePath`: no `..` (done), no `.`, no empty, no `\`, no NUL segment; `parseRange` spans inside the file; containment over a file-system model after the realpath fix | `respond` takes `FS` | 4–6 h |
| Source links | `sourceRelOk` / `relOk` imply no `..`, relative, `.lean`; `resolveSource` result `within` the root in the model | the same `FS` record | 2–3 h |
| Escaping | `jsStr` output has no raw `"`, `\`, CR, LF, `<`; `Serve.encodeSegment` output is in the unreserved set plus `%XX` | none | 2 h |
| Rect | `contains` ↔ coordinates inside; `isEmpty` → contains nothing; a split's two halves are disjoint and cover the parent (for the split helpers that layout uses) | none | 2–3 h |
| Mouse / key packing | `decode ∘ encode = id` for the GUI's packed event words (`bv_decide`) | the packing is done in C (`c/ideil_gui_input.c`); a Lean model of the packer is needed to state the round trip | 2–3 h |

About 25–35 theorems, 20–30 agent-hours, one package. Calibration from the spike: the
structural facts (undo, clamp) were one-liners after `simp`/`omega`; the server theorem needed
one round of adjusting `split`/`simp` to the shape of the compiled `if`/`match` (about 15
minutes). The risk is the `String.splitOn` facts: if core lacks them, use Batteries in the proofs
package.

## Not verified

- Effort figures beyond the spike's eight theorems are estimates.
- Whether core Lean 4.35.0 has enough `String.splitOn` / UTF-8 lemmas for items 4–6 and 14 was not
  checked lemma by lemma; Batteries may be needed.
- Whether the manual (Verso) can import the proofs package cleanly next to the app's library was
  not tried.
- The loop counts are `grep` counts of lines starting with `while` / `repeat`; a few may be in
  comments or IO code where they do not matter for proofs.
