# WP7-FX-THb: theme files and terminal input

Package FX-THb (round 7), the fixes of the review RV-TH and the QA pass QA-TH about the theme
designer's files and the terminal UI's input. Status: `docs/status/WP7-FX-THb.md`.

## 1. String control sequences in the terminal's input

The decoder (`Ideil/Term/Input.lean`) swallows every string control sequence whole: OSC (`ESC ]`,
whatever its first byte), DCS (`ESC P`), APC (`ESC _`), PM (`ESC ^`) and SOS (`ESC X`), up to BEL,
ST (`ESC \`), CAN or SUB. Its bytes are discarded as they come (`Decoder.str?` keeps one flag), so
an endless one costs no memory. Colour answers (TH16: at most 64 bytes, strict forms) are still
read on the way.

- **An `ESC` inside a string that is not followed by `\` belongs to the string.** The VT500 parser
  model ends the string at such an `ESC` and starts a new sequence there. Chosen against it: the
  brief's rule is that nothing of a string is ever a key, and the model would let a body carry
  `ESC [ A` or `ESC x` into the editor as keys.
- **Silence.** A string stays open across read timeouts until 5 s of stdin silence
  (`Input.stringQuietMs`, defined as `Input.pasteQuietMs`), then it is dropped and decoding starts
  afresh. The same rule and number as the bracketed paste (FX11), for the same reason: a writer
  starved of the processor may pause inside a long reply, and its tail must not be typed.
  Alternatives: drop at the first timeout (50 ms; a paused reply's tail is typed again), or a
  shorter quiet period (a different number for the same hazard). An unfinished colour answer kept
  in `pending` is dropped by the same rule.
- **An introducer alone at a timeout is its Alt chord**, as `ESC ]` already was: `ESC P`,
  `ESC X`, `ESC ^`, `ESC _` with nothing after them in the same burst wait for the next byte or the
  timeout (50 ms), then are Alt-Shift-P and so on. None of these chords is bound in IDEiL; the
  terminal panel passes them on 50 ms later than before.
- **The corner left**: one of those Alt chords held down with key repeat, two repeats arriving in
  one read, starts a string that swallows the following keys until a terminator or 5 s of silence.
- 8-bit C1 introducers (0x90, 0x9D, …) are not recognised: in UTF-8 those bytes are continuation
  bytes, and terminals in UTF-8 mode send the 7-bit forms.

## 2. One bounded reader for the settings folder

`ConfigDir.read` / `readText?` (every settings file's reader): a symbolic link is resolved first
(`realpath`), then `Rt.IO.readControl` reads only a regular file, decided without following a link
and again on the open descriptor, opened without blocking, never more than the cap; the bytes must
be UTF-8.

- **Links are followed, not refused.** `readControl` alone refuses links; the owner may keep
  `theme.conf` as a link into a folder of his own, so the path is resolved first and the resolved
  file read. A link to `/dev/zero` or a FIFO resolves to something that is not a regular file and
  is refused without being opened.
- **Caps** (bytes): 1 MiB for `config`, `commands`, `scratch`, `recent`, `projects` and the trust
  records; 4 MiB for a session and for `theme.conf` (4096 `#@` lines of 512 characters fit 2 MiB);
  64 MiB by default, for the data files IDEiL writes and reads back and the project files read
  through `readText?` (the auto-blueprint index and module data, a generated site's files,
  `lake-manifest.json`, a lakefile).
- **Saying why, once.** A settings file that is refused or is not UTF-8 is noted once per path
  per run (`ConfigDir.note`), shown on the launch message (`initialState`) or, for a later read, on
  the next tick (`App.afterTick`): `theme.conf not read: it is larger than 4 MiB; the default theme
  is used`. The session file keeps its own message (`session file ignored: …`); a session file that
  is not a regular file or too large is left where it is (only an unreadable or other-version file
  is moved aside to `.bad`, as before).
- **Trust records that cannot be read are not replaced**: granting or revoking trust then fails
  instead of writing a new store over the old one.
- Not routed through it: the blueprint cache record (a cache, rebuilt when it does not read), the
  Library's record (FX-PV gave it `readControlText`), recovery copies (their own reader).

## 3. A safe writer for the settings folder

`ConfigDir.writeText`: a temporary file of a name no other write uses, `<file>.<pid>-<n>.tmp`
beside the file, written, flushed to the disk (`F_FULLFSYNC`) and renamed over the file
(`Rt.IO.writeDurable`, which removes the temporary file on a failure); writes serialised inside the
process by one lock for all settings files (simpler than a lock per file, and the writes are
short); a temporary file left by a process that is gone (killed during a save) is removed by the
next write beside it.

- Settings files are now created with mode 0600 (`writeDurable`'s), where they were 0644.
- The stress test was chosen over a reading argument (QA could not make the old writer fail by
  runs): two tasks and two processes writing at once with a reader, and a writer process killed
  with SIGKILL at each step (`TestHooks.durableStandIn` in a child started in the test
  executable's writer mode).

## 4. Export for VS Code

- **Ask before replacing**: "`<name>` already exists. Replace it?", `[Replace] [Cancel]`, Cancel
  selected (the destructive button is never pre-selected, as the Explorer's delete dialogs). There
  is no native Save panel in either shell (TH8), so both ask; were one added, it would ask by
  itself and this question would be skipped there.
- **Write beside and rename over** (`writeDurable` with a fresh temporary name): a failed write
  leaves the old file whole, and a symbolic link at the named path is replaced by the new file
  while the file it points to is left as it is (the message says so). The alternatives were to
  refuse a link, or to write through it (what `ConfigDir.writeText` does for settings files):
  replacing the link is what a save panel does and touches nothing outside the named path.
- The exported file is created with mode 0600 (`writeDurable`'s).
- **The prompt**: the prefilled file name is selected (`QuickPickState.selFrom`), so typing
  replaces it; an absolute path typed or pasted after the unchanged prefill replaces the whole
  text (`QuickPickState.prefill`).

## 5. One save path for the theme

Preferences: Save Theme writes what the designer's Save writes: a designer tab's recipe for the
theme in use when there is one (`State.designerRecipe?`), else the recipe the designer would open
with (`ThemeFile.saveRecipeFor`: the file's own when its slot lines are the theme's, else the fit),
computed in the save job. This replaces TH4's default 4 ("Save Theme writes no recipe").

## 6. Which side of the theme file was edited

A file written with a recipe ends with `#@ digest = <slots> <recipe>`: 16 hex digits of a 64-bit
FNV-1a digest of the slot colours, and 16 of the recipe's `#@` lines as printed.

- **Two digests, not one.** The brief asks for a digest of the slot lines; a second of the recipe
  lines lets the loader tell "only the slots", "only the recipe" and "both" apart without deriving
  anything, so a file nobody edited costs no derive at launch (one derive is needed only when the
  recipe was edited, to give the theme it describes).
- Only the recipe edited: the recipe wins, the theme is derived from it, no override.
  Only the slot lines edited: they win as overrides (TH4). Both: TH4's rule, and the launch message
  says that both were edited. A wrong digest only means "edited" (both sides differ, so the slot
  lines win). A line not understood (not two words of 16 hex digits), oversized or hostile is
  reported as an ignored line and the file reads as before. A file without the line reads as
  before.
- The digest line is written only when the reconciled recipe derives exactly the slot lines, so an
  unedited file is never taken for an edited one.
- An older build reads the digest line as a `#@` line it does not understand and reports one
  ignored line.
- The "both edited" note is on the launch message, not on the designer's hint row: the hint row's
  note (`outsideNote`) gets only the list of slots from `recipeMsg`, whose signature belongs to the
  designer's other fix package; the designer still lists the slots that became overrides.

## Defaults taken, pending the owner's review

1. Every string control sequence is swallowed up to BEL, ST, CAN or SUB, an `ESC` inside it
   included; 5 s of silence (the paste's number) drops an unterminated one.
2. The settings caps: 1 MiB (config, commands, scratch, recent, projects, trust), 4 MiB (session,
   theme), 64 MiB (data and project files read through the settings reader).
3. A settings file that is a link is followed to a regular file (refused when it leads to anything
   else).
4. Settings files and exported themes are written with mode 0600.
5. Export onto a symbolic link replaces the link with the new file and leaves its target as it
   is (alternatives: refuse, or write through the link).
6. The export question is asked in both shells (no native Save panel exists).
7. Save Theme outside the designer writes the designer's recipe, a fit when the file has none for
   the theme (replaces TH4's default 4).
8. The digest line holds two digests (slots and recipe); "both edited" is said on the launch
   message.
