# R8-L1: Blueprint: Create from Code (BP6, carried over from round 7)

Seat O2, after R8-FXD landed. Decision record: `docs/decisions/WP8-R8-L1-create-from-code.md`.

## What it does

**Blueprint: Create from Code** (palette; `ideil-engine --create-blueprint DIR [--folder NAME]` from a
terminal) writes a Verso blueprint for the folder's Lake project into a new folder `blueprint/` beside
its library, from the site IDEiL generated from the compiled code: a chapter per module, a node per
declaration with `(lean := …)` and `(uses := …)`, the informal statement the generator found (else the
docstring, else a placeholder), a proof block per theorem, the graph and summary pages; its own Lake
package (the project by path, the forks at the generator's pins, the project's dependencies used in
place); `BlueprintMain.lean`, which opens when the folder is written. When `blueprint/` exists nothing
is written and a dialog offers `blueprint-2/` (Cancel selected). Trusted folders only. Nothing outside
the new folder is written; deleting the folder undoes it.

Code: `Ideil/Project/Scaffold.lean`, `Ideil/UI/RunScaffold.lean`, `AppJob.scaffold`,
`AppMsg.scaffoldDone` / `scaffoldAsk`, `DialogAction.createBlueprint`, `EngineMain.lean`
(`--create-blueprint`).

## Tests

- Stub unit `Scaffold.run` (`LeanTests/Scaffold.lean`, 21 checks): property checks over 2,000 seeded
  strings with hostile pieces (Lean string literals read back by Lean's own decoder; Verso text one
  line, every active character escaped, read back as the input folded; formulas, code and paragraphs
  without a line break, control character or unclosed span; labels; imports), the plan of a project
  with hostile names and docstrings, the folder (refused without data; written; asked with
  `blueprint-2`; written there; existing folder or other name refused; project files and the first
  folder byte-identical), the command (job, restricted prompt, the dialog, Create, the opened file,
  the trust effect). It found one bug, fixed: a line break inside a formula or code span was dropped
  with the control characters, gluing words.
- By hand on an APFS copy of `/tmp/rok5`: `--code-site`, then `--create-blueprint --folder
  blueprint-2` (Rokicki has `blueprint/`): 7 chapters, 83 nodes; `lake build` in the new folder offline
  (9,930 jobs, the forks taken from the project's packages) and `lake exe vbp build` both exit 0; the
  site has the chapters, graph, summary and stats pages.
- `bash tests/build/scaffold_build.sh`: a scratch project with a hostile module name and site data
  full of hostile text (quotes, backslashes, `:::` lines, fences, braces, `%%%`, `-/`, formulas, a
  formula around a backtick, control characters, guillemets, non-ASCII, list and quote markers)
  through `--create-blueprint`, `lake build` and `lake exe vbp build` offline: every text shown
  literally, formulas as formulas, no block made from the text, the project's files unchanged. With
  `{` taken out of the escaped set it fails (the build breaks).
- Terminal scenario `tests/scenarios/blueprint_create_from_code.txt` (pty): created in `blueprint/`,
  the tab opened; again: the dialog, Create, `blueprint-2/`; again: Esc writes nothing.
- Hidden GUI flow `scaffold` (`tests/gui/t1b.sh`, flows `t1b_web_scaffold` and
  `t1b_web_scaffold_build`) on an APFS clone of `/tmp/rok5`: the dialog, `Create in blueprint-2`,
  the message and tab; then with `blueprint-2/` as the open folder Blueprint: Build and Blueprint:
  Open show the new blueprint's chapters and a node of the project's code in the web view; the
  project's files unchanged.
- A scratch prototype of the escaping against the real Verso parser: 51 hostile strings in titles,
  node texts and formulas compile and render literally.

## Behaviour found by the GUI flow

The Blueprint commands act on the open folder (`State.bpRoot` is the tree's root), not on the active
tab's workspace: with the project open and the new `BlueprintMain.lean` tab active, Blueprint: Build
builds the project's own blueprint (or its generated site). The message, the folder's README and the
manual now say to open the new folder to build it. Making the Blueprint commands follow the active
tab's Lake workspace is a separate change (it touches every Blueprint command), left for the owner.

## Not verified

- A first build of a blueprint whose project does not already have the forks (Lake then fetches them;
  not run, no network).
