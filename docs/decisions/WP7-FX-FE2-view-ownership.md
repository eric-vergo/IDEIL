# WP7-FX-FE2: what is drawn, what a press hits and what an answer belongs to

Spec: the task brief (fixes from the review RV-FE2; no block in `docs/PLAN-7.md`). Status:
`docs/status/WP7-FX-FE2.md`. Bug rows: `docs/qa/BUGS.md`, block FX-FE2. Models:
`docs/decisions/WP7-FE17-smooth-scrolling.md`, `WP7-FE13-pane-scroll.md`, `WP7-FX7-far-jumps.md`.

## Choices between real alternatives

1. **The eases advance after the batch, not at its tick.** A press is mapped by the GUI shell with the
   hit map of the frame drawn last; the reducer then saw it after the batch's tick had advanced every
   ease. Two ways out: rewind the eases for a press (the editor's ease can be put back, but a wheel run
   posts its points through the surface's own wheel arm and cannot be taken back exactly at a clamp),
   or let the tick only mark the eases due (`SmoothState.due`) and advance them once the batch's events
   are through (`State.afterEvents`, which `App.applyEvents` calls; `State.easeFrame`). The second was
   taken: one place, exact for every surface, and the frame drawn after the batch still shows the eases
   at the tick's time. A notch or a key in the batch now starts from the position actually drawn, which
   is the rule FE17 stated.
2. **Background answers carry a job number, not a document identity.** A process-wide identity given
   when an editor document is made would need every place that makes an `EditorDoc` (tests included) to
   take a fresh number; a number given when a job is asked for (`State.jobSeq`, `State.nextJob`) is
   carried by the request and the answer and needs no change to how tabs are made. The answer is matched
   by that number alone, so a tab saved under another name while its job runs still takes its own answer
   (which also removes the 30 s wait of review finding A7).
3. **Normal forms are restored before every frame** (`State.prepareFrame`): the panel list's wheel view
   (`panelViewNorm`) and every position kept as a row and a part of it (`normRowSubs`). The alternative,
   restoring them at each place a list or the row height changes, misses the places that are not
   reducer steps (the Problems list follows the diagnostics, which engine updates set outside the
   reducer; a zoom's new cell arrives through the shell's geometry). Each check reads a few numbers when
   nothing is to be done; the Problems count and the display rows are what the frame draws anyway.
4. **The point pass is kept whole.** The shell kept the state `pxEvents` returned only when one of a
   list of fields changed. A per-step "changed" flag would touch every step's signature; instead the
   shell keeps the whole returned state (each step hands back the very state it got when an event is
   not its own, so nothing else can change) and asks for a frame when an event was taken or the state is
   not that very state (`IdeilGui.pxPass`). The stub helpers drive the same step.
5. **Sub-point coordinates are bounded before the back end, by dropping or cutting** (`ChromeOp.fitSub`,
   bound 2^30 hundredths of a point), and `subWord` also saturates. Saturating alone would keep a glyph
   at the word's end (harmless, but drawn work) and would turn a rule spanning the whole range into
   a wrong width; cutting a rule to the bound keeps the part any window can show.

## Defaults taken, pending the owner's review

1. **A list replaced by a new one is shown from its top** (a new search, references answered again, an
   audit or a Sorries refresh), as VS Code shows new results; a list that only shrinks keeps its view,
   brought within the list.
2. **A wheel run over a surface other than an editor ends where it is when the surface shows another
   document** (the infoview after a tab switch, the panel after a tab change): its position belongs to a
   surface no longer shown and cannot be put at the target without it. The editor's ease, and a wheel run
   over an editor group, end at their target on their own document, as VS Code finishes each editor's
   animation on its own scrollable.
3. **After a zoom the first line moves on by the whole rows the kept offset now holds** (line 10 and 17 pt
   at 18 pt rows becomes line 11 and 2 pt at 15 pt rows), the normal form the wheel itself uses; the
   fraction of the row is not carried over (the old row height is not known where the form is restored).
4. **`SplitView.proportionalOf` of all-zero sizes is an even split.** Not reachable through the app
   today (the session loader refuses a zero in `splitRatio`, `Points.proportionsOf` turns `0 : 0` into
   `1 : 1` and keeps a right group of at least 1 point, the terminal's groups likewise), repaired at the
   source so that the proved path independence (`layout_layout_proportional`) holds for every split
   view it builds.

## Noted, not changed (outside the package)

- A press in the editor scroll bar's track pages (one view); VS Code's default
  (`editor.scrollbar.scrollByPage` off) jumps to the pressed position.
- `SplitView.saveProportions` would save all-zero proportions for proportional views of size 0 with
  other content; no proportional view in the app has a zero minimum.
