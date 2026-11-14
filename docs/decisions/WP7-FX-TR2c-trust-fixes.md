# WP7-FX-TR2c: the Trust 2 QA pass's fixes: hooks, the banner, trust at every start, names, Stop Trusting

The defects of QA pass QA-TR2 beyond the review's (QA10-QATR2-01 to 08 and the pass's notes), each
reproduced first; the record is `docs/qa/BUGS.md` QA10-QATR2-01 to 09.

## The launch code on a real bundle

FX-TR2b's change (the launch code no longer asks elan in the opened folder) was checked on a bundle
from `scripts/bundle-app.sh --flavour test`, hidden, with a scratch `ELAN_HOME` of logging stubs:
a `lean-toolchain` in the folder, only in its parent, none, and the terminal panel opened before the
prompt is answered. No stub ran and the app started no child; the panel's `PATH` held no folder of
the project and no toolchain but IDEiL's own. `tests/gui/t1b.sh launch-elan` now has the three runs
and fails on any stub call anywhere; with `IDEIL_BUNDLE_APP` it runs on a real bundle. Nothing in the
launch code needed changing.

What the panel's shell runs when the user types `lean` is the user's command: with IDEiL's own
toolchain installed (as IDEiL requires) its `bin` heads `PATH` and `lean --version` prints IDEiL's
version; without it the command reaches `$ELAN_HOME/bin/lean`, as in any terminal and in VS Code's
terminal in restricted mode.

## Hook variables in the product

FX-TR2b's rule, applied to the variables left: a variable that makes the product run another
program, load other code or behave as a test is a hook (`Ideil.Rt.TestHooks`, read by the test
build only, its name checked out of the shipped binaries by `scripts/product-check.sh static`).

| variable | what it does | now |
|---|---|---|
| `IDEIL_TOOLCHAIN` | the folder whose `bin/con-leche` and `bin/leanchecker` the kernel check runs; their answer is shown as a verified check | hook (`toolchain`) |
| `IDEIL_GUI_NO_DIALOGS` | no native file dialog (scripted runs) | hook (`guiNoDialogs`) |
| `IDEIL_WEB_TEST_URL` | what Open URL in Web View starts with | hook (`webTestUrl`) |
| `IDEIL_WEB_EXTERNAL` | `tab`: other sites load in the web tab instead of the browser | hook (`webExternal`); same comment block, same class |
| `IDEIL_DOCS_BASE` | the site Open in Docs links to | hook (`docsBase`); same block |
| `LEAN_SYSROOT` | Lean's own variable: the toolchain root IDEiL loads `.olean` files from and whose checkers it runs | **stays**: it is Lean's convention, honoured by Lean's own `findSysroot` inside the product's runtime and by `lean`, and IDEiL passes it to its own children (the generator, `lean --run`); it reaches no further than `ELAN_HOME`, which stays as the user's own environment |
| `IDEIL_DOCS` | the folder of the manual's site Help ▸ Documentation serves | **stays**: the terminal `ideil` outside a bundle finds the manual only through it (its message says so); the pages are content shown in the web view under the same rules as any site IDEiL serves (a link acts only after a press; IDEiL's own `lean:` links resolve inside their roots); it starts no program |
| `IDEIL_SOURCE` | IDEiL's source tree, which the manual's source links open (`off`: none) | **stays**: a link opens a `.lean`, `.c`, `.m` or `.h` file under that tree read-only, after a press; a Lean file opened that way is elaborated only if its folder is trusted, like any file |
| `ELAN_HOME`, `PATH`, `SHELL` | the user's own environment | stay |

## The banner's colours

| option | for | against |
|---|---|---|
| new `banner.background` / `banner.foreground` slots | VS Code themes that set them explicitly import them | a slot touches the slot table, the rules, six generated preset tables and the generator; the designer's sample scenes have no banner |
| **VS Code's defaults for those keys: the list's active selection** (chosen) | the pair is a slot the designer already measures; every shipped preset reaches 4.5:1 (tested); no table changes | a theme's own `banner.*` keys are not read |

A theme whose selection pair is below 4.5:1 still gets readable text: white or black, whichever
contrasts more on the background.

## Trust at every start

| option | for | against |
|---|---|---|
| the bridge's restart path only (the finding's place) | one check | the supervised engine replaces its worker on its own (header change, memory, a stuck worker); the built-in engine elaborated a file reloaded after the swap without any restart |
| **a gate in every engine: asked before each worker or server start (`Supervised.State.gate`, `External.Config.gate`), each restart and each text handed to it (`openDoc`, `update`); the bridge's restart path also turns the tab restricted and stops the workspace's kept engines** (chosen) | every way a folder's code reaches an engine passes one function (`EngineBridge.engineGate`), with the path made canonical at that moment | a trust lookup per text sent to an engine (on the engine's thread, a few file reads) |

## Names

One set, `Ideil.Core.Invisible.kind?`, for names and for editor text; `Screen.safeChar` is what every
cell and the GUI's texts show. Added: the soft hyphen, the combining grapheme joiner, the Hangul
fillers, the Khmer inherent vowels, the Mongolian vowel separator, the line and paragraph
separators and the tag characters (the characters VS Code's invisible-character highlight also
boxes that show as nothing in a name). C0 controls and DEL show as their Control Pictures (`␇`,
`␛`, `␡`), as VS Code's `editor.renderControlCharacters` draws them; a tab stays a blank, as in VS
Code. `WebPolicy.unsafeChar` and `ThemeFile.hostileChar` use the same set.

## The panel's tabs at a narrow width

VS Code moves the tabs that do not fit into an overflow (`…`) menu and keeps the active one. IDEiL
leaves them out (they stay reachable by their commands and keys) and keeps the active one in place
of the last that fit; the overflow menu is not built.

## Copies of a folder that is gone

| option | for | against |
|---|---|---|
| age them out after some days | the folder stays small | deletes unsaved text that may exist nowhere else |
| **show them: a start without a folder restores them, as VS Code restores the backups of a missing folder in an empty window** (chosen) | nothing is lost; the user decides; a save or a close without saving removes the copy | they appear only in a window without a folder |

## Stop Trusting

`Workspace: Manage Trust…` on a trusted folder shows its state and the trust records that cover it,
with **Stop Trusting** and **Close** (Close selected: the destructive button is never pre-selected,
as for the delete dialogs). Stop Trusting removes those records; the folder goes to restricted mode
with its banner at once (the prompt is not opened again by itself), the served site stops, a
running build is cancelled, and the engine restarts, so its start path refuses and the workspace's
engines stop.

## Defaults taken, pending the owner's review

1. **Stop Trusting in Manage Trust**, as VS Code's Manage Workspace Trust can take trust back.
2. **Stop Trusting removes every record that covers the folder, a parent folder's included**, and the
   dialog lists them first (so a parent's record also stops covering its other folders); VS Code
   leaves a parent's trust in place.
3. **After Stop Trusting no prompt opens by itself** (the banner's Trust… asks), as VS Code's window
   after Don't Trust.
4. **`LEAN_SYSROOT`, `IDEIL_DOCS` and `IDEIL_SOURCE` stay honoured by the product**; `IDEIL_TOOLCHAIN`,
   `IDEIL_GUI_NO_DIALOGS`, `IDEIL_WEB_TEST_URL`, `IDEIL_WEB_EXTERNAL` and `IDEIL_DOCS_BASE` are
   test hooks.
5. **The banner takes the list selection's colours** (VS Code's defaults for `banner.*`), with white
   or black when that pair is unreadable; `banner.*` keys of an imported theme are not read.
6. **The marked set** above, and **C0 controls as Control Pictures** in names, titles, cells and the
   editor (a tab a blank). FX-TR2b's default "the terminal title shows a control character as a
   space" becomes its picture, as the cells.
7. **Narrow panel**: tabs that do not fit are left out, no overflow menu.
8. **Copies of a folder that is gone** are restored in a window without a folder.
9. **Blueprint Build in restricted mode** on a project without a blueprint of its own asks the trust
   question again (it generates the site from the build), as the other site entry points do; the
   trust flow's stale expectation was replaced by that.

## References

- `docs/qa/BUGS.md` QA10-QATR2-01 to 09; the pass `PASS-QA-TR2.md` (kept by the overseer).
- `LeanTests/TrustFixes.lean`, `tests/pty/test_trust_restart.py`, `tests/gui/t1b.sh` (`launch-elan`,
  `trust`).
- VS Code: `banner.background` / `banner.foreground` defaults; `editor.renderControlCharacters`; the
  backup service's handling of a missing folder; Manage Workspace Trust.
