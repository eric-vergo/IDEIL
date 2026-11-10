# WP5-T1b: assertions in the scripted GUI (expect / probe / web)

Package T1 part 2 of `docs/PLAN-5.md`. Status: `docs/status/WP5-T1b.md`.

## Problem

The scripted GUI runs (`scripts/gui-drive.sh`, `IDEIL_GUI_SCRIPT`) could only *act*: their checks were
pixel probes on shots (`tests/gui/png_probe.py`), trace lines grepped by the shell (`IDEIL_WEB_TRACE`),
or files on disk. A flow whose effect is state (the active tab, the cursor line after a jump, an open
menu) or lives inside a web page (the find bar's count, the theme switch, a link's target) had no
automated check that would fail when it broke; WKWebView pages could not be typed into at all (B7's
find bar was real-input only).

## Decision

Three script steps (`IdeilGui/Script.lean`), all assertions or page actions, no new input path:

- `expect [ms] <key…> <op> <pattern>`: wait (default 10 s) until the probe `key` satisfies `op`
  (`~` contains, `!~`, `=`, `!=`; both sides trimmed for `=`) — else the app prints
  `ideil-gui script: expect failed (step n, ms): … got: <value>` and exits 3 (gui-drive reports the
  exit code and the log tail). It is evaluated only in a frame in which no script event was injected,
  so it sees the state after the steps before it (as `shot` does). Waiting replaces most `wait`
  guesses: a flow is as fast as the app.
- `probe <key…>`: print the value (debugging a script).
- `web <id> <verb> [arg]`: an action inside web tab `id`'s page (`click <css>`, `clicktext <text>`,
  `type <text>`, `key Enter|S-Enter|Esc`, `scroll <y>`, `eval <js>`) as JavaScript evaluated in the
  tab's `WKWebView`, or a native verb on its window (`find`: the in-page find bar as Cmd-F opens it;
  `button <title>`: a detached window's strip button; `close`: the detached window's close button).

Probes (`IdeilGui/Probe.lean`) read the state and the composed screen of the last presented frame,
which `Loop.present` leaves in two refs (no work in a normal run): `tab title file kind cursor line
lines dirty readonly diags tabs tabs2 group docs focus mode overlay message clipboard panel sidebar
infoview prefs pinned paused goals webtabs freshness screen chrome targets`, `target <name>`,
`filecount <path> <text>` (`$VAR` from the app's environment), `page <id> <query>` and `log <text>`.
`screen` is the frame's cell text plus the pixel chrome's text ops, `chrome` only the latter: a
label drawn anywhere is assertable without knowing where V4 will put it. Page queries
(`IdeilGui/WebTest.lean`: `url title scrolly win findcount`, `text <css>`, `count <css>`,
`attr <name> <css>`, `js <expr>`) go through `c/ideil_gui_webtest.m` (`ideil_gui_webview_query`);
the answer comes back on the web event queue as `evalr id tag result`, which the raylib backend keeps
for the probe and filters out of the reducer's events. A waiting `expect page` asks again every 150 ms.

## Why this and not …

- *Real input through `mac-drive.sh`*: needs the macOS grants and the GUI lock for longer, is
  timing-sensitive and cannot read state; it stays for QA-3. The scripted runs are deterministic and
  run in `gui-smoke.sh`.
- *A state dump file per frame*: costs I/O every frame and the shell would need a parser; the
  in-process probe is a string comparison only while an `expect` waits.
- *Synthesised `NSEvent`s into the web view*: possible, but key routing into WebKit depends on window
  focus, which a background-launched scripted app does not reliably have. JavaScript clicks follow the
  same navigation path (`decidePolicyForNavigationAction`: `lean:` links become jumps), and the find bar
  is the same script Cmd-F runs. What is *not* covered this way is the key routing itself (Cmd-F
  reaching `ideil_webview_find`, Cmd-C in the page): stub-tested in Lean where it is Lean
  (`webview3.m`'s routing is native) and real-input QA otherwise.

## Limits

- Patterns lose repeated spaces (the step is split on spaces); CSS selectors containing ` ~ ` (the
  sibling combinator) or a lone `=` word cannot be used in an `expect` key.
- Answers are cut at 2000 characters; tabs / newlines become spaces.
- `expect` failure exits the process (code 3) without the shell's shutdown (a test-only path: the
  in-process site server dies with the process).
