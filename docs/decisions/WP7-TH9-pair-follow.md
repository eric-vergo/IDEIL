# WP7-TH9: the light and dark pair, the Pair view, following the macOS appearance

2026-11-13, TH9. Spec: the task brief (no block in `docs/PLAN-7.md`), the theme designer's
architecture record (`docs/research/round7/THEME-DESIGNER.md`, the Pair view, "TH9"), decision 81
(no colour-blindness view). Status: `docs/status/WP7-TH9.md`. Code: `Ideil/UI/ThemeRecipe.lean`
(`pairUp`, `paired`, `follow`, `ThemeFollow`, `ThemeChoice`), `Ideil/UI/ThemeEditor/Edit.lean`
(`showMode`, `inputsFor`, `changedIn`, `rederiveSet`, `otherSpec`, `followSystem`,
`followMacCmd`), `ThemeEditor/{Layout,Header,Tray,Preview,Keys}.lean`, `ThemePreview/Kick.lean`
(`otherStep`), `Draw/Embed.lean` (`designerEmbeds`), `PxFrame.embedTiles`, `RunTheme.lean`
(`applyTheme`, the pick), `Project/ThemeFile.lean` (`designerRecipe`, `loadFollow`),
`IdeilGui/Loop.lean` (`appearanceEvents`), `c/ideil_gui_appear.c`. Tests:
`LeanTests/ThPair.lean`, `tests/scenarios/TH9_theme_pair.txt`, `tests/gui/th9_pair_follow.txt`.

## 1. Generating the other mode keeps every contrast target, not only the ratios

- **Chosen: `pairUp` = TH3's `pair` (each override's lightness re-solved for the contrast it had,
  pinned colours copied as they are), then a lightness-only pass with `fixJointIn` over every
  unpinned foreground of a declared pair that meets its target in the shown mode and fails in the
  other** (a few passes: a moved foreground can carry slots linked to it). `pair` alone keeps a
  ratio against one surface; a slot drawn on several surfaces of different lightness in the other
  mode then misses a target (10 of the fixtures fail without the pass: every fitted VS Code preset
  generated back, Light+ and Light 2026 generated dark).
- *Re-run Fit on the generated spec*: changes far more than lightness and costs about 150 ms.
  Rejected.
- The one case the pass cannot meet is a pinned surface: a dark gutter pinned into a light mode
  leaves the git marks drawn on it and on the light editor without one lightness that meets both.
  The test checks that only such pairs are lost.

## 2. When the other mode is generated

- **Chosen: on the first Mode switch of a recipe that is not a pair, and on `o`**. The recipe then
  says it is a pair (`#@ pair = on`), and later switches show the other mode as edited. Undo
  restores the recipe before the switch.
- *Never automatically, only on `o`*: the first switch of a fitted Dark 2026 would show the rules'
  light mode with none of the theme's own colours carried over, which looks like a different
  theme. Rejected.

## 3. The Pair view in the GUI: two embeds of one port

- **Chosen: the other preview is the same port's scene (same scene, same size) themed with the
  other mode's spec, resolved with that mode's palette and embedded at the second region's corner
  with the first preview's size**. The other spec is held with the recipe's inputs for that mode
  and derived again only where they changed (0.19 ms for a shared seed). Pointing, the probe line
  and the reach stay on the shown mode's preview.
- *Pointing in both previews*: two maps, two reach computations per edit, for a preview whose
  purpose is to show the other mode. Not built; a press there does nothing.
- An embed's tiles are now cut to its points as well as its host cell rectangle (BUGS
  QA10-TH9-01): with one preview the overrun fell off the window's edge.

## 4. Reading the macOS appearance

- **Chosen: plain C over CoreFoundation (`c/ideil_gui_appear.c`): the global preferences'
  `AppleInterfaceStyle` after `CFPreferencesAppSynchronize`, polled by the loop at most every
  500 ms while following is on** (the idle wait wakes at least every 200 ms). No new Objective-C,
  25 lines, read only.
- *`NSApp.effectiveAppearance`*: IDEiL sets `NSApp.appearance` itself so the title bar follows the
  theme, so it would report IDEiL's choice, not the system's; and it is Objective-C. Rejected.
- *The distributed notification `AppleInterfaceThemeChangedNotification`*: no poll, but its
  callback cannot wake the idle wait without posting an event, which needs Objective-C. Rejected.

## 5. VS Code as the reference: what was compared

The pinned test copy's own code (`/tmp/ideil-vscode`, VS Code 1.145.3; its workbench bundle and
messages read, the copy not launched): with `window.autoDetectColorScheme` on, the theme comes
from `workbench.preferredDarkColorTheme` (default "Dark 2026") or
`workbench.preferredLightColorTheme` (default "Light 2026") by the system's appearance, applied on
every change of it; the theme pick is titled "Select Color Theme for System Dark Mode" (or Light),
and a theme picked there is written to the preferred setting of the present appearance
(`getColorThemeSettingId`), not to `workbench.colorTheme`. IDEiL does the same: a hand pick while
following becomes the theme for the present appearance, the pick's title names it, and the
defaults are Dark 2026 and Light 2026.

## Defaults taken, pending the owner's review

1. Keys: `m` the Mode switch, `Shift-M` Follow macOS, `o` generate the other mode again, `Shift-P`
   the Pair view (the record named only `P`).
2. The first Mode switch of a theme of one mode generates its other mode (section 2).
3. A generated mode's name: `Dark` and `Light` swapped in the name unless that gives a built-in
   theme's name ("Solarized Dark" → "Solarized Light"), else the mode in parentheses
   ("Dark 2026 (light)").
4. The Pair view puts the dark mode on the left and the light mode on the right whichever is
   edited; a preview narrower than twice 24 cells shows one mode.
5. Following the appearance is the GUI's only: the terminal `ideil` does not read it (the command
   says so). Following is saved with the theme's recipe (`#@ follow = on`, the designer's Save);
   turned on from the command or the pick it lasts for the session, as a theme picked from the
   list does. A theme picked by hand while following is the theme for the present appearance for
   the session (VS Code writes it to its settings).
6. Turned on outside the designer, following takes the pair in use (IDEiL Dark or Light, or the
   pair a designer tab holds for the theme in use); otherwise the choices stay Dark 2026 and
   Light 2026 until one is picked, as VS Code. A Mode switch by hand while following shows that
   mode until the next change of the appearance.
7. At a launch that follows, the first frame shows the file's saved mode; the matching mode is
   applied after the first read of the appearance (the next step).
8. `View ▸ Follow macOS Appearance` and a last row "Follow macOS appearance" (on / off) in the
   Color Theme list (GUI only).
