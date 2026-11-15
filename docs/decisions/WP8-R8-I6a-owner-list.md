# WP8-R8-I6a: the owner's-list changes

Status: accepted (round 8, batch R8-I6a). Inputs: decisions 108 and 114 of `docs/PLAN-8.md`, the rows of
`docs/qa/round8/OWNER-LIST.md` they name, VS Code's documented behaviour (the pinned test copy is gone; nothing
was downloaded). The search items have their own records: `WP8-R8-I6a-case-folding.md` and
`WP8-R8-I6a-search-on-type.md`.

## Choices between real alternatives

1. **Build priority.** A build the user starts (F7, Build, Blueprint: Build, Rebuild (force), Build and Serve)
   is spawned without a clamp (the default class, as a build typed in a terminal); the builds IDEiL starts itself
   (a rebuild on save or on opening a stale site: `BlueprintOp.buildAuto`; the Library's, the code site's and
   `lake setup-file` for a fast start) keep the utility clamp. A spawn can only lower a child's class, so the
   resident blueprint session keeps the class it started at: a build by hand on a session an automatic build
   started replaces it (one cold start), and an automatic build reuses whichever session is live. Rejected:
   one class for the session whatever started it (a by-hand build would run at utility after a save).
2. **"Waiting for Lean…".** Shown in place of the goals once the bridge holds the current text and the check's
   progress is known to be before the caret's line (both the supervised worker and the external server report
   it). Right after an edit, before the engine has the new text, the progress is unknown and the last goals stay
   marked `(updating…)`, so a keystroke does not blank the infoview. The text keeps the repository's ellipsis.
3. **The terminal's toolchain once trusted.** A shell opened in a trusted folder gets the app's `PATH` without
   IDEiL's own toolchain directory, so elan's shim directory (already next on the app's `PATH`) leads. Rejected:
   reading the folder's toolchain with `ElanToolchain.forDir` and putting that toolchain's `bin` first (it would
   put a directory the folder chooses on `PATH`, fix the toolchain at the folder's root while the shell can `cd`
   elsewhere, and go stale when the file changes); putting elan's directory first explicitly (the same in the
   app, and in the terminal UI it would reorder the user's own `PATH`). The level is read once per shell start;
   a running shell keeps its environment (as any shell does), which the guide says.
4. **Stay restricted remembered.** A second file beside the trust file (`trust.restricted`), in the trust file's
   format and rules, rather than a marker inside the trust file (an older IDEiL reading it would see a record
   there). A record matches exactly its own path; the prompt's **Stay restricted** button remembers, Esc closes
   the prompt for the session only; **Trust** and **Stop Trusting** forget it; **Forget Choice** appears in the
   prompt that Manage Trust and the banner open. A Stay restricted pressed on a stale prompt for a folder trusted
   meanwhile writes nothing, and the file is never read or written when it is the trust file under another name.
5. **Help ▸ Documentation.** The manual opens at `manual/` when books are served beside it; its front page links
   `../reference/` and `../` (the listing). Rejected: injecting a bar into the served page (the server would
   rewrite a page it otherwise serves byte for byte). The links do not work where the manual is served without
   the books (a development build with `IDEIL_BOOKS=off`); the paragraph says where they work.
6. **Follow macOS Appearance across launches.** VS Code's three settings by name in the UI config. A theme is
   remembered by its name in the Color Theme list (the presets, IDEiL's pair, "Custom (theme.conf)"); an edited
   theme that is not saved has no name, and the last remembered name stays. A theme file saved with
   `#@ follow = on` still wins at launch.
7. **The long-line marker.** A press sets the editor tab's `renderAll` (VS Code's `stopRenderingLineAfter` of -1
   for that editor). VS Code then lays out the whole line (a 2,000,000-character line takes seconds there); IDEiL
   draws a window of 20,000 codepoints from the multiple of 10,000 at or before the scroll, so the whole line is
   drawn as the scroll reaches each part and a frame costs what that window costs (a wheel step mid-line on a
   2,000,000-character line measured 1.9 ms, as on a 2,000-character one). The setting lasts for the tab's life.
8. **C1 controls.** Only the app's editor cells draw them as the font does (U+0085 as U+FFFD, VS Code's rule); the
   terminal UI keeps U+FFFD for every one, because a C1 control written to the host terminal is a control
   sequence (SECURITY S-14). Bidirectional and invisible characters stay marked in both.
9. **Folder git colours.** Conflict over deleted over modified (and renamed) over added over untracked. VS Code's
   git extension ranks a conflict above a modified file above the rest and a folder takes its most important
   child's decoration; where that ranking ties, deleted and added were put first. Not checked against VS Code's
   source in this batch.
10. **The find widget in a very narrow group** keeps its VS Code width and runs past the group's left edge, drawn
    inside a clip of the group and with its hit targets cut to it, so a press beside the group never lands on
    the part cut off.

## Not done in this landing

Items 4 (scroll bars in the quick pick, the pickers, the Library page and the designer's list), 6 (the OUTLINE
section at any height) and 9 (the banner's `banner.*` theme keys, an overflow menu for the panel tabs): see the
status file.
