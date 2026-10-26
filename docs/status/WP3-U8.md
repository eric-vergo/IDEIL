# WP3-U8 status: VS Code chrome and declaration marks

**Done.** `ChromePrefs` gating (GUI on, terminal off, `IDEIL_CHROME=on|off`, `UIConfig.chrome`),
breadcrumbs row (clickable), tab `×`, status items with drop order and clicks, OUTLINE section
from cached symbols, indent guides, infoview `⌖ ‖` / `n goals` / `[ Restart File ]`, panel ` ⤢ ×`,
and (not gated, both shells) declaration marks `✓ ✓✓ ? ! ✗ ⟳` in the gutter's leading cell from
`EngineUpdate.declStatus`. Decision: `docs/decisions/WP3-U8-chrome.md`.

Files: `Ideil/UI/Chrome.lean` (new, pure), `Ideil/UI/RunChrome.lean` (new: presses, symbols kick,
Enter on Restart), `Layout.lean` (`ChromePrefs`, `breadcrumbs`), `State.lean` (`EditorDoc.symbols/
symbolsAsk/symbolsGot`, `outlineOpen`, `panelRowsPrev`, `tabLabel`/`tabAt`, `goalsAllowed`,
`infoState`), `View.lean` (marks, guides, breadcrumbs, outline, panel buttons, `statusChrome`,
panel underline deco), `Infoview.lean` (buttons), `Theme.lean`/`ThemeSpec.lean` (`breadcrumbFg`,
`indentGuide`, GUI status), `Nav.lean` (`UISymbol.range`), `EngineBridge.lean` (range, paused),
`RunNav.lean` (cache), `RunBounds.lean` (`withChrome`), `Reduce.lean`/`RunMenu.lean` (`tabAt`),
`Update.lean`/`Run.lean` (hooks), `App.lean`, `IdeilGui/Loop.lean` (gating, pointer).

Tests: `LeanTests/Unit.lean` `ChromeT` (geometry invariance, tabAt close, status drop order and
hits, breadcrumbs incl. nested symbol, indent guide fixture, glyph precedence, first line only,
body edit clears, ✓✓, outline rows/jump/fold, symbols request + cache, infoview pin/pause/restart,
panel ⤢/×); `LeanTests/GuiFeatures.lean` §21 (140x40 GUI frame); scenarios
`73_chrome_tui.txt`, `74_decl_marks.txt`; `tests/gui/chrome.txt` (real GUI shot via
`GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded" scripts/gui-drive.sh tests/gui/chrome.txt
tests/engine/fixtures/status.lean tests/fixtures/ok.lean`).
