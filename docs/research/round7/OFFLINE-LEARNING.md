# Learning Lean offline in IDEiL: textbooks, games, docs (round 7 research, agent A)

Written 2026-11-12. Facts were collected by a Sonnet helper from each repository's `LICENSE`, `README`,
`lean-toolchain` and `lake-manifest.json` (raw files) and the GitHub API, then spot-checked by me (FPIL's README
licence paragraph and missing `LICENSE`; TPIL's and NNG4's toolchains; math2001's missing `LICENSE`; NNG4's
manifest; the GameServer package's licence). **This is not legal advice**; the licence notes are what the files say,
and round 7's release-rights audit (agent C) should own the final reading.

## What IDEiL already has to build on

- A **local HTTP server + web tab** for a built Verso site: Help ▸ Documentation serves the IDEiL manual
  (`manual/_out/html-multi`, 362 pages, 80 MB in the bundle, 0 remote requests; NIGHT-REPORT-6 (b) 7, (c)). The verso
  fork's `feat/vendor-web-assets` made Verso pages load without a CDN (NIGHT-REPORT-6 (d)). Any Verso book is served
  the same way.
- **Lean code blocks that open in the editor**: the manual's `lean:` links (NIGHT-REPORT-6 (f) 4) — the mechanism a
  "run this example" button would reuse.
- **`IDEIL_DOCS_BASE`** (`Ideil/UI/RunDocs.lean`): "Go: Open Documentation" can point at any docs root, so a locally
  generated doc-gen4 tree is a configuration change, not a feature.
- A Mathlib `v4.35.0` (`56a00585`) build cache on this Mac (`~/.cache/mathlib`, used by the test projects;
  HANDOFF "Test projects"). **Mathematics in Lean's source repository and the Natural Number Game pin exactly this
  Mathlib revision**, as does the Robo game — one shared Mathlib build serves all three.

## Inventory

Sizes are GitHub's repository size (source, with history), not the built HTML; "Mathlib" gives the pinned revision.

| resource | licence (as the files say) | format | toolchain / Mathlib | size | how IDEiL would serve it | exercises in the editor |
|---|---|---|---|---|---|---|
| **Theorem Proving in Lean 4** <https://github.com/leanprover/theorem_proving_in_lean4> | `LICENSE`: "Apache License Version 2.0, January 2004"; nothing separate for the prose (**the prose's licence is not stated separately — presumably the same, flag it**) | **Verso** (`book/`, `lake exe tpil` → `book/_out/html-multi`) | book `v4.34.0-rc1` (checked), examples `v4.33.0`; no Mathlib | 39 MB repo | build once with IDEiL's Verso pipeline (as the manual), ship or download the `html-multi` tree, serve through the docs server | yes: the examples are core Lean; a "Open in Scratchpad" on each code block |
| **Functional Programming in Lean** <https://github.com/leanprover/fp-lean> | **no `LICENSE` file** (checked, 404). README: "The original version of the book was released by Microsoft Corporation in 2023 under a Creative Commons Attribution 4.0 International License. The current version has been modified … these changes are copyright 2023-2025 Lean FRO, LLC." `LICENSE-ASSETS` is CC BY 4.0. **The licence of the FRO's modifications and of the example code is unclear** | Verso (`lake exe fp-lean`) | `v4.34.0-rc1`; no Mathlib | 30 MB | as TPIL | yes (core Lean programs; some examples need a C compiler, README) |
| **Mathematics in Lean** <https://github.com/leanprover-community/mathematics_in_lean> (user repo), source <https://github.com/avigad/mathematics_in_lean_source> | Apache-2.0 (`LICENSE`); prose not stated separately (flag) | **Sphinx** (RTD theme) generated from marked-up Lean; the user repo ships the `.lean` exercise and solution files and the built HTML; a PDF exists | user repo `v4.34.0` / Mathlib `5ed29652`; **source repo `v4.35.0` / Mathlib `56a00585`** | 67 MB / 1.6 MB | serve the built HTML (static) in a web tab; the exercises are a Lake project IDEiL opens | **the best fit**: the book is *made of* exercise files — open `MIL/C02_Basics/S01_Calculating.lean`, work, compare with `solutions/` |
| **Lean Language Reference** <https://github.com/leanprover/reference-manual> | `LICENSE` "Apache License 2.0" (prose flag as above) | Verso | main on `v4.36.0-rc2`; per-release branches/tags exist on the site (`/doc/reference/4.35.0/`), not checked in the repo | **471 MB repo** | build the 4.35.0 version once (no downloadable HTML archive found; the latest GitHub release `release-2025-03-28` has no assets); serve as the manual | examples are core Lean |
| **Verso user's guide** (in <https://github.com/leanprover/verso>, `doc/`) | Apache-2.0; vendored JS (KaTeX, elasticlunr, marked, popper, tippy, axe-core) each under its own licence | Verso | follows Verso | small | IDEiL's verso fork can build it as it builds the manual | — |
| **Metaprogramming in Lean 4** <https://github.com/leanprover-community/lean4-metaprogramming-book> | Apache-2.0 (prose flag) | **mdBook**, Markdown generated from Lean by `mdgen`; a PDF release asset | `v4.36.0-rc2`; batteries, no Mathlib | 0.6 MB | static mdBook HTML in a web tab (mdBook output is self-contained) | the `lean/` sources are a Lake project |
| **Type Checking in Lean 4** <https://github.com/ammkrn/type_checking_in_lean4> | Apache-2.0 | mdBook | none | 0.15 MB | static HTML | — (and topical: IDEiL ships kernel checkers) |
| **Logic and Proof** (Lean 4) <https://github.com/leanprover-community/logic_and_proof> | Apache-2.0 | Sphinx + LaTeX (unverified) | no `lean-toolchain` at the root (unverified where) | n/a | static HTML | unverified |
| **The Mechanics of Proof** <https://github.com/hrmacbeth/math2001> | **NO LICENCE FILE** (checked, 404; GitHub detects none) | Lean files + built `html/` | **`v4.3.0`** (very stale) / old Mathlib | 5.6 MB | **cannot bundle** (all rights reserved by default); can only link | would need its own 2023 Mathlib |
| **Hitchhiker's Guide to Logical Verification 2025** <https://github.com/lean-forward/logical_verification_2025> | **NO LICENCE FILE** | Lean project + PDFs | `v4.14.0` / Mathlib "stable" | 4 MB | cannot bundle; link | old toolchain |
| **A Glimpse of Lean** <https://github.com/PatrickMassot/GlimpseOfLean> | Apache-2.0 | plain Lean exercise files | `v4.27.0` / Mathlib `a3a10db0` | 0.3 MB | open as a project | yes, but needs its own (older) Mathlib build |
| **Formalising Mathematics** (2024: <https://github.com/ImperialCollegeLondon/formalising-mathematics-2024>; 2026: <https://github.com/b-mehta/formalising-mathematics-notes>) | 2024: Apache-2.0, `v4.5.0-rc1` (stale); 2026: an MIT file that names "CodeRefinery" as copyright holder (**looks like a template leftover — unclear**) | Lean + notes site | 2026: `v4.32.0` | — | link only until the licence is clear | yes (2026, older Mathlib) |
| **Tactic "spellbook"** <https://github.com/madvorak/lean4-tactics> | Unlicense (public domain) | README tables | — | 0.1 MB | render the Markdown in IDEiL's own Markdown preview | — |
| **Mathlib API docs** <https://leanprover-community.github.io/mathlib4_docs/> | Mathlib Apache-2.0; doc-gen4 Apache-2.0 | doc-gen4 HTML generated in CI (the `mathlib4_docs` repo is only a lakefile) | Mathlib main on `v4.36.0-rc2` | **generated size not published** (several GB likely, unverified) | (a) generate once locally with doc-gen4 against the shared Mathlib build and point `IDEIL_DOCS_BASE` at it; (b) keep the hosted site as today | — |
| **Natural Number Game** <https://github.com/leanprover-community/NNG4> | game content: Apache-2.0. **But it requires `GameServer` (<https://github.com/hhu-adam/GameServer>, `LICENSE`: "GNU GENERAL PUBLIC LICENSE Version 3", checked)**, and the server/client <https://github.com/leanprover-community/lean4game> is **GPL-3.0** (Robo images CC BY 4.0) | **lean4game** game: a Lake project using GameServer's DSL; played through a Node server + React client that runs Lean under bubblewrap (README) | **`v4.35.0` / Mathlib `56a00585`** (checked) — IDEiL's own pin | 2.5 MB | see "Games" below | the game *is* exercises |
| **Other games** (README table of lean4game): Robo (Apache-2.0, `v4.35.0`, Mathlib `56a00585`, 249 MB repo), Set Theory Game (GPL-3.0, `v4.23.0`), Logic intro (MIT, `v4.7.0`), Knights and Knaves (MIT), Linear Algebra (MIT), Real Analysis (Apache-2.0), Reintroduction to Proofs (MIT), Number Theory (MIT) | as listed; all need GameServer (GPL-3.0) to build | lean4game | toolchains vary (several stale) | — | as NNG | yes |
| **Lean Zulip archive** <https://leanprover-community.github.io/archive/> | **no stated licence**; user messages | static HTML | — | large | **do not bundle**; link | — |

The learn page <https://lean-lang.org/learn> links: FPIL, TPIL, MIL, the Reference, the FAQ; Mathlib API docs,
Hitchhiker's Guide, Logic and Proof, Mechanics of Proof; NNG and the game server; tools (Loogle, Verso, LeanExplore,
LeanSearch, LeanDojo, REPL, Pantograph, Lean4Web); CSLib, Reservoir, the playground.

**Trademark.** The Lean trademark policy (<https://lean-lang.org/trademark-policy>, read by the helper) says use of
the name must not look official or endorsed. A "Library" shelf titled e.g. "Lean books (community)" with each book's
own title and attribution is fine in spirit; avoid "Official Lean documentation" wording in IDEiL's UI.

## Games: three ways, ranked

1. **IDEiL as a game player that the user fills by download** (recommended, M–L). The user picks a game; IDEiL
   clones it and runs `lake build` once (NNG4 and Robo share IDEiL's Mathlib pin, so only GameServer and the game
   build). IDEiL then plays it natively: the level text in a Markdown/Verso pane, the proof in the editor, goals in the
   infoview, the tactic/theorem inventory as a side list. The level data comes from the game's compiled environment
   (GameServer stores the game, worlds, levels, hints and inventories as environment extensions; reading them in
   IDEiL's embedded engine is the job — **the exact data format was not checked**). IDEiL distributes **no GPL code**:
   the user downloads GameServer as a game dependency, exactly as with VS Code. IDEiL's code that reads the game data
   must not copy GameServer source (clean-room reading of the published data structures; agent C's audit should look).
2. **Run the lean4game server locally and show it in a web tab** (M). Needs Node, npm and bubblewrap (Linux-only), so
   on macOS it runs only via Docker (the Dev Container route in `doc/game/running_locally.md`). Heavy, not offline
   from first use, and bundling it would put GPL-3.0 code into the app. Not recommended.
3. **Bundle built games** (S to build, but **blocked**): the built game contains GameServer (GPL-3.0). Only acceptable
   if IDEiL ships under GPL-compatible terms for that component; a release-rights question.

## Bundling vs download-once

| model | what | pros | cons |
|---|---|---|---|
| **in the bundle** | built HTML of TPIL, the Reference (4.35.0), Metaprogramming, Type Checking, the Verso guide (all Apache-2.0, flag the prose) | works on first launch with no network | +tens of MB each (the manual alone is 80 MB; built sizes not measured); a rebuild per toolchain bump; attribution in `docs/THIRD-PARTY.md` and the shipped licence texts |
| **download once** (a "Library" page: Get / Update / Remove) | MIL (Mathlib-heavy), games, FPIL until its licence is clear, local Mathlib docs | the app stays small; the user accepts each licence; nothing GPL in the bundle | needs the network once; IDEiL must cache under `~/Library/Caches/ideil` (never `~/.config/ideil`), and test isolation must cover it (home-guard) |

Update mechanism: each library item records its source URL, the commit or tag it was built from and the toolchain;
"Update" fetches the tag matching IDEiL's toolchain (the books tag per Lean release; unverified per repository) and
rebuilds; an item pinned to another toolchain is shown as "needs Lean 4.x" and opened with the external engine
(round 6's external engine already handles other toolchains, with fewer features).

## Recommended first set

1. **Mathematics in Lean (source repo pin, `v4.35.0` / Mathlib `56a00585`)** — download once; book in a web tab,
   exercises in the editor, solutions one click away. Apache-2.0; same Mathlib as IDEiL's tests. Effort M (the
   Sphinx HTML is static; the work is the Library page and the "open exercise / show solution" flow).
2. **Theorem Proving in Lean 4 + the Language Reference (4.35.0)** — built with IDEiL's Verso pipeline, bundled (or
   downloaded once), each code block "Open in Scratchpad". Apache-2.0 (flag the prose wording). Effort S–M.
3. **Natural Number Game, played natively, game downloaded by the user** — the most attractive learning item and on
   IDEiL's exact toolchain and Mathlib; GPL kept out of the bundle by design. Effort L (a game player); do the data
   format check first (S).

Second wave: Metaprogramming in Lean 4 and Type Checking in Lean 4 (mdBook, Apache, tiny); local Mathlib docs via
doc-gen4 + `IDEIL_DOCS_BASE` (measure size and time first); FPIL once its licence is clarified; Robo (Apache, same
Mathlib, large repo). Do not bundle: Mechanics of Proof, Hitchhiker's Guide (no licence), Set Theory Game (GPL),
the Zulip archive (no licence).

## Not verified

- Built HTML sizes of every book (only repository sizes were read); the size and generation time of Mathlib's
  doc-gen4 output.
- Whether "Apache-2.0" in the book repositories is meant to cover the prose (no separate statement found in TPIL,
  MIL, Reference, Metaprogramming).
- FPIL: the licence of the Lean FRO's modifications and of the code examples.
- Whether the books publish a tag per Lean release (`v4.35.0`) that IDEiL could follow.
- GameServer's stored level data format, and whether it can be read without GameServer code.
- Logic and Proof's Lean 4 toolchain and format; Formaloversum; LFTCM 2024 materials (not found).
- The b-mehta 2026 course's licence holder.
- Mathlib's own tactic cheat sheet.
- Nothing was built or downloaded; no book was rendered in IDEiL.
