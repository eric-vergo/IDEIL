# WP7-FE14: the Documentation button and the Welcome logo above the title

The owner, on the in-app manual: "Incredible. Lets make this a dedicated button (like blueprint)". Decision 18
of `docs/PLAN-7.md` carries round 6's leftover: the Welcome logo above the title. Spec: `docs/PLAN-7.md` §3.1
FE14. Status: `docs/status/WP7-FE14.md`.

## 1. The activity bar's Documentation item

`PxSide.Item.docs`, right under Blueprint (the order is Explorer, Search, Source Control, Blueprint,
Documentation, then the gear at the bottom). Its named target is `activity:docs`, its tooltip "Documentation",
and a press runs `Command.helpDocs` (Help: Documentation) through the same `actionAt?` path as the other items.
No new command: the menu entry, the palette and the button do the same thing, as VS Code's view commands and
their activity items do.

**Icon.** Blueprint already uses `book`. Candidates from the vendored Codicons: `library` (a shelf of books),
`question` (VS Code's Help), `mortar-board`, `notebook`. Taken: `library`. It reads as "reference books" beside
Blueprint's single book, and the manual's tab is where the bundled books join it (LB2). `question` would suggest
VS Code's Help menu items (Get Started, Report Issue), which this item is not.

**Open or focus.** Before, Help: Documentation always asked for the manual's server and reused a tab whose URL
started with the manual's, loading the manual's front page in it. A reader deep in the API reference who pressed
the button would lose their page. Now the command first looks for the manual's tab (`State.docsTab?`: the web
tab whose `site` is the served manual's URL, recorded in `SiteState.docsUrl?` when `docsServed` arrives) and,
when there is one, activates it as it stands (`activateWebTab id none`: its group, its window when detached, no
load). Without one it asks for the server as before. Alternatives considered: a separate "focus" command for the
button only (two behaviours for one name), and recognising the tab by title (the page title replaces it).

## 2. The Welcome logo above the title

The mark (64 points, its 52-point tile on the rows' left edge) sits at the content's top; the title keeps its
column and it and every row under it move down by `logoShift` (68: the tile and a 16-point gap).

Round 6 kept the mark beside the title because moving rows would break the scripts that press fixed cells. That
reason no longer holds: scripted cell presses carry no point and go to the reducer's cells unchanged
(`IdeilGui.remapMouse`), and a real pointer is mapped through the same placement the painter uses
(`PxWelcome.cellAt?` on `placed`), so a press lands on the row drawn under it with or without the mark (checked
row by row in `R6A1bLogo`).

**When the mark is left out.** Without a logo file, on rows narrower than `logoMinW`, when the page is scrolled
past the title, and when the 68 points would push a row off the page (`showsLogo` compares the placement with
and without the drop). Content wins over the mark on a short window. The alternative, always drawing it and
letting the rows fall off, hides recent entries to show a picture.

## Goldens

All nine golden references change in one commit (`591032fc`): every shot has the activity bar's new item (282
pixels at 2× in the bar's tile, nothing else), and `v3_0_empty` also shows the mark above the title. The hit and
frame digests (`tests/b5/hit-digests.txt`) were re-pinned in their own commit after a probe dump of the parent
and the branch differed only in the item's target, icon, probe points and press action.

## Defaults taken, pending the owner's review

1. The icon is `library`.
2. The item sits directly under Blueprint (not at the bottom beside the gear).
3. Help: Documentation (menu and palette too, not only the button) brings an open manual tab forward on its
   current page instead of reloading the front page.
4. The Welcome mark is dropped, not the rows, when the window is too short for both.
