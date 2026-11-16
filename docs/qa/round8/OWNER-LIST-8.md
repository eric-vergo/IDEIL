# Round 8: the owner's confirmations

For Eric's end-of-round session. Every item is built as described under "Now"; you answer "keep" or "change"
(to the alternative). Numbers are stable (A for defaults built, B for decisions not built on a guess) and match
the overseer's list; a missing number is an item kept out of the repository. The groups are sized for "tick to
change" questions of at most four options each. Where IDEiL differs from VS Code, the item says what VS Code
does. Items marked **settled** were answered by a later decision and need no answer.

The batch still running at the time of writing (see [`docs/NIGHT-REPORT-8.md`](../../NIGHT-REPORT-8.md), "In
progress at the time of writing") may change A35 and A39; ask those two after it lands.

## A. Defaults to confirm

### Group 1: blueprint page look

- **A1** A statement with no Lean side breaks the divider of its run. Now: the line stops at it. Alternative:
  keep its prose in the left column so the line continues.
- **A2** A linked node keeps its tint while it is the link target. Alternative: the tint fades.
- **A3** The "cleanest" values: a 1 px divider in the soft border colour, 2 rem between nodes, a 200 ms
  animation; each is one CSS property. Alternative: other values you name.

### Group 2: what generated sites show

- **A20** PILean figures in blueprints are a plain `<img>` with no play/pause control; a leftover figure file is
  a warning, not an error; SVG files open as text in IDEiL. Alternative: a control, an error, or an image tab for
  SVG.
- **A27** Build-time math on by default and sized to match KaTeX on the page. Partly superseded: inline formulas
  now break across lines (A31) and node previews and code-site statements are typeset at build time (A36);
  docstrings keep KaTeX. The longest test page grows from 1.0 to 1.6 MB. Alternative: off by default.
- **A31** A formula too long for the TeX-rule layout (roughly 12,000 atoms and up) becomes one unbreakable box
  with a warning; an inline piece wider than the line is scaled down, not scrolled; a few glyphs stay as design
  differences from KaTeX (the dots of `\ldots`, `\centerdot`, `\diagup`, some AMS triangles). Alternative:
  scroll, or match KaTeX's glyphs.
- **A36** Hover preview cards keep their formulas inside each cached fragment, so a site's preview cache grows
  (Rokicki code site 1.6 → 4.4 MB); a page that draws a graph with its own script shows TeX source in node views
  unless it loads KaTeX; the `\ne` slash is New Computer Modern's own (0.25 em below the baseline; KaTeX and
  classic TeX 0.22); the app bundle carries 5 of the 29 New Computer Modern files (4.5 MiB). Alternative: share
  the per-page store with preview cards; draw the slash at 0.22 em.

### Group 3: marks

- **A13** Tab mark colours are held to 3 : 1 contrast, not 4.5 : 1. VS Code's own decoration colours reach
  3.1–3.2 : 1. Alternative: 4.5 : 1.
- **A32** A tab whose text changed while it was hidden says `?` ("Changed since its last check") in a dim colour
  and is checked when shown; gutter marks below an edit disappear until fresh results arrive; the empty Problems
  tab counts open Lean files that are not checked, also with the engine off; a Comparator answer is dropped
  whenever another file is saved; a reopened image shows "checking…". VS Code has no such tab state.
  Alternative: keep the last mark until a new result.
- **A35** Wording of what marks mean ([`docs/decisions/WP8-R8-X5-what-proved-means.md`](../../decisions/WP8-R8-X5-what-proved-means.md)):
  "Lean complete" for no `sorry` (alternative "sorry-free"); the headline "Lean statement proved" (stricter
  alternative "Same Lean statement, no sorry, permitted axioms"); no numbering on sites generated from code;
  without a `comparator.json` the permitted axioms are the standard three; an extra axiom or `native_decide`
  removes a node's check mark; paper references and attestations in `informal-claims.json`, shown as "Author's
  claim" and "Attested by …", never as a check; a source line under every chapter card with Lean beside it; the
  editor's audit says "Printed statements match"; an image tab says "matches its manifest"; the feature name "the
  verified re-check" is kept. (Ask after the running batch lands.)
- **A39** Two positive marks: a double tick in the success colour (this saved text accepted by a second checker
  against imports confirmed on disk) and a dimmed single tick (no errors, Lean's inline kernel only); in the
  one-cell gutter they differ by colour only; the engine's idle mark is the word `idle`; a restricted folder's
  terminal starts in your home folder with a notice; commit, stash, add and reset from IDEiL are refused in a
  repository whose own config defines filter drivers (alternative: run them when trusted); an import edited but
  not rebuilt is not detected; imports are identified by modification time and size, asked every 2 seconds.
  (Ask after the running batch lands: it reconsiders the dim tick's glyph.)

### Group 4: window chrome

- **A7** No check mark on View ▸ Status Bar (a native checked menu item needs new Objective-C). VS Code shows a
  check mark on its Status Bar entry. Alternative: B7.
- **A8** List scroll bars show while the pointer is over the list, with no fade. VS Code fades its scroll bars out
  shortly after the pointer stops. Alternative: a fade.
- **A9** Terminal UI: the right-click route to panel tabs moved from the status bar to the panel header's labels.
  Alternative: keep both.
- **A15** The other-toolchain note stays in the tab hover only when the status bar is hidden. Alternative: a
  one-time banner.

### Group 5: files and trust

- **A6** Esc on the trust prompt counts for the session only; only "Stay restricted" is remembered. VS Code:
  closing its trust dialog leaves the folder restricted and asks again next time. Alternative: remember Esc too.
- **A14** A refused image file's tab opens, then closes, with the reason on the message line. VS Code keeps the tab
  open and shows the reason in it. Alternative: as VS Code.
- **A16** Files opened by the user follow symlinks, as VS Code does; caps: text 256 MiB, images 64 MiB.
  Alternative: other caps.
- **A17** A build started by hand replaces a blueprint session that an automatic build started (one cold start).
  Alternative: let the automatic one finish first.

### Group 6: editor and engine

- **A10** A glyph warm-up blocks about 0.1 s right after the window first appears (first text 52 ms → 11 ms).
  Alternative: no warm-up.
- **A11** The undo history keeps up to 1,000 steps on any file. Alternative: another limit.
- **A12** No worker is kept after its tab closes (reopening is already faster than VS Code's: 4.1–4.6 s against
  7.8 s). VS Code's Lean extension also closes the file's worker when its tab closes. Alternative: keep one warm.
- **A18** "Waiting for Lean…" is not shown while an edit is still unsent; the old goals are marked "(updating…)".
  Alternative: show it at once.

### Group 7: search, git and the manual

- **A4** Where VS Code ties, a folder's git colour follows: conflict, deleted, modified, added, untracked. VS
  Code's own order was not re-read. Alternative: another order.
- **A5** The manual's top links to the books work only inside the app, where the books are served. Alternative:
  links to the books' public sites outside the app.

### Group 8: project TeX macros

- **A28** Macros are read only where the generated sites read them (`tex_prelude` literals, the leanblueprint
  folder's TeX files; no `.sty`); re-read after a save and when the window gains focus; a restricted folder reads
  none. Its argument rule is superseded by A33.
- **A33** Macros take the declared number of arguments, as the site does; one case left: a name `\let` to a
  built-in that the project then redefines is shown as rejected rather than drawn wrong. Alternative: draw it.

### Group 9: LeAnTeX

- **A21** LeAnTeX bundles two hyphenation pattern sets under their own permissive terms. Alternative: one.
- **A22** Fonts: New Computer Modern, 29 GUST-licensed files, unmodified; the folder is marked as an unmodified
  selection of the CTAN package (the licence treats distributing a selection as a modification); one file
  (`NewCM08-BookItalic.otf`) has no licence string inside the file; the GUST licence text is not in the package
  (the LPPL 1.3c text is included). Alternative: ship the whole package.
- **A24** **Settled** (decision 123, "Keep them"): the committed LuaLaTeX output fixtures keep the sizes TeX set
  each glyph at, with a notice saying exactly what they contain; the metric files themselves are read at run time
  from an installed TeX.
- **A25** TeX-rule formulas are drawn with New Computer Modern Math glyphs at TeX's positions (alternative:
  outlines from the OFL Computer Modern Type 1 fonts); the `\mapsto` bar and `\hookrightarrow` hooks are not
  drawn yet.

### Group 10: PILean

- **A19** The plot legend is a row under the title; math in New Computer Modern Math; HTML output uses inline
  styles (an external style sheet is an option). Alternative: a legend inside the plot.
- **A26** Labels through LeAnTeX (package `leantex/` in PILean): math in the KaTeX-compatible layout so pictures
  are the same on every machine; a rejected or over-long label falls back to the built-in lettering; one ink
  colour per label. Alternative: the TeX-rule layout where TeX is installed.
- **A38** After the `Rat` change: the exact layer is in namespace `PILean.Exact`; the proved example is `sin` on
  [−3, 3] by its degree-15 Taylor polynomial with 96 steps, δ = 1/2000 (0.072 pixel at gallery size); the command
  `figure_proves fig thm` ties a figure to a theorem; the Taylor lemma is
  `PILeanMathlib.abs_sin_sub_taylor_le`. Alternative: other names or another example.

### Group 11: forks and projects

- **A23** New files in the verso-blueprint fork follow upstream's header (a copyright line naming the Lean FRO,
  you as author). Alternative: IDEiL's header without a copyright line.
- **A29** subverso is required through the long-lived fork branch `release/verso-v4.35.0` (not its `main`, which
  Verso 4.35 does not build against); lakefiles name long-lived branches, manifests pin commits; `sbs` is history
  only. Alternative: none practical until Verso moves.
- **A30** Mathematics in Lean is pinned at its newest commit (Lean and Mathlib 4.34.0; it has no 4.35 revision);
  the Get dialog says it needs about 8 GB once built and that Build (F7) downloads Lean 4.34.0 and Mathlib.
  Alternative: hold it back until a 4.35 revision exists.
- **A34** Rokicki's Constant: your `lean-4.35` branch (pull request #1) was merged as part of the blueprint
  change; the workflow pins GitHub's actions at the major versions your old workflow used and installs elan from
  a pinned release script; no pull-request trigger; a 120-minute build limit; the site shows the commit and build
  time (so it is not byte-reproducible); your old 4.34 packages are kept in the checkout at
  `.lake/packages-v4.34.1`. Alternative: any of these changed.

### Group 12: pictures

- **A37** Drawn file-type icons are on by default (`fileIcons = drawn | glyph`); light or dark icons follow the
  editor background; a `.lean` file inside a folder named `blueprint` shows the Verso-document icon; every
  app-icon size is drawn from the geometry; quick open shows no file icons. VS Code shows file icons in Quick
  Open. Alternative: icons in quick open, or glyph icons by default.
- **A40** Manual pictures: figures numbered across the whole manual; screenshots with the status bar hidden;
  four shots dim everything but the callouts; callouts are gold discs with an outline and a numbered legend; the
  proof figures in their own chapter; only the 12-layer graph, no module-level graphs; no figure for
  `ChromeOp.translate`. Alternative: any of these changed.

## B. Decisions asked for

### Group B-1: blueprint and layout

- **B1** Blueprint commands act on the open folder, so after Create from Code the new `blueprint/` folder must be
  opened as a folder before Blueprint: Build works. Make Blueprint commands follow the active tab's project
  instead? (VS Code's commands act on the workspace folder of the active editor.)
- **B3** Graph layout: PILean's is not yet good enough to replace Graphviz in the generator (crossings
  1.08–1.38×, clustered graphs 1.56–1.72× edge length). Keep Graphviz for now (recommended)?
- **B14** The carry-over inventory ([`docs/status/WP8-R8-I6.md`](../../status/WP8-R8-I6.md)) has 22 rows "needs
  your decision"; the noticeable ones are B7 to B13. Go through the rest now, or in round 9?

### Group B-2: small native changes (Objective-C)

- **B2** A proper answer to macOS's quit request at log-out or restart needs a few lines of Objective-C. Allow?
- **B7** A check mark on View ▸ Status Bar (needs Objective-C; goes with B2). Recommended: yes, with B2.
- **B12** A pressed `mailto:` link reloads the tab's page before the address goes to the system; one condition of
  Objective-C would keep the page. Recommended: yes.
- **B8** Test builds only: let the engine keep an inherited quiet crash handler, so deliberate test crashes
  write no crash reports. Recommended: yes.

### Group B-3: as VS Code does

- **B9** Show build output at once, as VS Code does (today it appears on the next half-second background frame).
  Recommended: yes.
- **B10** Split Editor opens the same file in the new group, as VS Code does. Recommended: yes.
- **B11** Go to File on a file already open in the other group opens it in the active group, as VS Code does.
  Recommended: yes.

### Group B-4: housekeeping and hand-outs

- **B13** Delete the two old capture-tool crash reports in `~/Library/Logs/DiagnosticReports` and about 8 GB of
  old drag recordings in `/tmp/r8-i1-*`. Recommended: yes.
- **B16** The review packet on what "proved" means, for reviewers that start cold
  ([`docs/review/round8/proved-packet/`](../review/round8/proved-packet/README.md)): which models review it, and
  when. Hand it out after the running batch has updated it.

### Settled by later decisions

- **B6** **Settled** (you merged the fork pull requests; decision 122 lets the run merge its own gated pull
  requests inside your forks and tell you after).
- **B15** **Settled** (you merged verso-blueprint#4; IDEiL's pin moved after).
- **B17** **Settled** (decision 138: the Language Reference's download approved; the reference was rebuilt and is
  byte-identical apart from its fingerprint).
