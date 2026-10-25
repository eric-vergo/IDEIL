# Usability and discoverability after QA round 2

Ranked by how much each item costs a first-time user, from the real screens in
`docs/qa/round2/shots/` (build of WP-13, macOS arm64, Lean 4.35.0). Round 1's list is in
`docs/qa/round1/USABILITY.md`. Items 1 (wrap), 3 (path), 4 (crash message), 6 (`F1 help` in the
bar), 7 (help legend) and 9 (contrast) of that list were done in WP-08.

## F1 content against the actual keys

`Ideil/UI/Update.lean` binds: printable keys, Enter, Tab, Backspace, Delete, paste, arrows,
Home/End, PgUp/PgDn, Ctrl-Home/End, Ctrl-S, Ctrl-Q, Ctrl-Z, Ctrl-Y, Ctrl-L, Ctrl-R, Ctrl-G,
Ctrl-H/F1, Ctrl-B, Ctrl-E/F8, Esc. The full help (`r2_help_80x24`) lists every one of them,
Ctrl-B ("lake build (project root)") and Ctrl-E / F8 ("next build error") included, plus the
E/W/I, ✓/⟳/✗ and kernel/check legend. Gaps:

* Esc has three jobs that the help does not name: it hides the build panel, cancels the quit
  prompt and clears the message. The help only says "Esc closes this help". The build panel's
  own header does say "(Ctrl-E next error, Esc hides)".
* The compact help (`r2_help_40x12`, `r2_help_60x16`; used below 23 rows) lists Ctrl-E but not
  F8, and has no legend. It is used at 60x16, where the legend would fit in a second column.
* Nothing explains `interp:` (WP-11: "our interpreter computed exactly what Lean printed"),
  `.ideil-recover`, or the `#eval` guard's `IDEIL_EVAL_GUARD`. The guard message on open
  names its switch, which covers that case.

## Ranked list

1. **`F1 help` is almost never visible** (QA2-03, **fixed in WP-13** with a gray `F1 help` at the
   right end of an otherwise empty message row).
   The status bar appends `| F1 help` only when it fits.
   With real labels it does not fit at 80 columns (`r2_status_80`) and, once the check has
   finished (`check: con-leche ✓ 1279 (452 ms)`), not at 100 either (`r2_lake_build_embedded`).
   So a first-time user at the default 80x24 never sees a hint that help exists. Options: put
   `F1 help` on the message line at open when there is no other message and no diagnostic
   under the cursor; or drop `kernel: cpp`, which is the default, from the bar (it says which
   kernel is used, and only matters when someone chose lean4lean).
2. **`kill -9` and the OOM killer lose every unsaved edit** (QA2-07). The recovery copy is written only
   from a signal handler (TERM/HUP/INT/QUIT/ABRT/SEGV/BUS). SIGKILL cannot be caught
   (`r2_crash_KILL_after`, no `.ideil-recover`), and SIGKILL is what the OOM killer sends: the
   QA1-02 case (50k-line file in the embedded engine) still loses edits that way. A periodic
   recovery write from Lean (say every 30 s while dirty, plus on idle) would cover it.
3. **The recovery round trip is manual.** On reopen the message says `Recovery copy from a
   crash: x.lean.ideil-recover (compare, then delete it)` (`r2_crash_TERM_reopen`). IDEIL has no
   diff, no "restore" key, and no way to open a second file. A user has to quit, compare in a
   shell, copy the file over and delete it. Opening `x.lean.ideil-recover` in IDEIL works
   (`r2_crash_open_recover_file`, it elaborates as Lean), but Ctrl-S then saves to the recovery
   file. A key that swaps the recovery text into the buffer (dirty, undoable) would close the
   loop.
4. **Ctrl-H opens help, and Ctrl-H is byte 0x08** (QA2-08). Terminals that send ^H for Backspace (a
   `stty erase ^H` setup, some serial consoles) or for Ctrl-Backspace (Windows Terminal,
   GNOME Terminal) open the help overlay when the user meant to
   delete. `Ideil/Term/Input.lean` maps 0x08 to `.ctrl 'h'`. F1 alone would be safer, with 0x08
   as Backspace.
5. **Embedded engine on a foreign-toolchain project shows green** (QA2-10). `r2_lake_foreign_embedded`:
   the message line says `toolchain … v4.99.0 differs …: use --engine external`, but the bar
   shows `embedded ✓ [v4.99.0]` and `check: con-leche ✓`, because the file was elaborated with
   4.35.0. The `#eval` guard already switches engines on its own; the toolchain check could
   do the same.
6. **Panic messages under the external engine are mostly backtrace** (QA2-09). `r2_wrap_panic`: the
   3-row message shows `PANIC at … boom backtrace: 0 libleanshared.dylib 0x… print_backtrace`,
   so the backtrace fills the rows QA1-09's wrap made room for. `LEAN_BACKTRACE=0` in the
   server's environment, or cutting the message at `backtrace:`, would keep it to the panic text.
7. **Wide characters (QA1-13) are still garbled** (`r2_qa113_wide`): `def 名前` shows as
   `def 名 : :`, and the cursor is placed by codepoints, not cells.
8. **A build error in another file is only named** (`build 1/1: Lakeproj/Bad.lean:6:8 (not the
   open file)`, `r2_lake_ctrl_e_embedded`). It is a known WP-05 limit. With one file per
   process it needs a "reopen on that file" path.
9. **Path shortening is uneven** at 100 columns: `…ideil-qa2/g.lean`, `/tmp/ideil-qa2/g.lean`
   and `…/ideil-qa2/g.lean` for the same file as labels change (`r2_guard_*`, `r2_interp_ok`).
   The cut is not always at a `/`. This is P3, but the bar flickers between forms as the
   check label changes length.
10. Still open from round 1: no Lean input method (`\to`, `\alpha`); no search, word movement
   or selection.

## First-run experience (80x24, `ideil new.lean`)

The first frame (`r2_first_run_0s`, a path in `/tmp`) shows an empty buffer, the status bar
`IDEIL  …/new.lean  Ln 1, Col 1  | embedded ✓ | kernel: cpp | check: con-leche ✓` and nothing
else: no hint about F1 (item 1), save or quit. The check of an empty, not yet existing file
runs and reports ✓, which is harmless but says nothing. Byte 0x08 opens the help
(`r2_ctrl_h_byte`, item 4). Since WP-13 the message row shows the gray `F1 help` hint here. A file with `#eval` opens with a two-row message about
the guard (`r2_guard_default`), which is clear and names the switch. A file in a never-built
Lake project opens with `E` on the import line and `project: imports not built: run build
(Ctrl-B)` (`r2_lake_fresh_embedded`), which is the best first-run message in the app: it
says what is wrong and which key fixes it.
