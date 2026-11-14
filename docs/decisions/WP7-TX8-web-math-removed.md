# WP7-TX8: the web-view math renderer removed, LeAnTeX the only engine

Spec: `docs/PLAN-7.md` §3.5 "TX8 - Remove the web-view renderer (stage 6)" and the task brief (FX-TX's list "For TX8",
QA-TX's answer 2). Status: `docs/status/WP7-TX8.md`. Builds on `docs/decisions/WP7-TX4-lean-math.md` (LeAnTeX's back
end), `WP7-TX6-pane-math.md` (hovers and the infoview) and `WP7-FX-TX-math-edges.md` (the gaps QA-TX named).

## 1. What went

Every formula of the GUI is laid out by LeAnTeX in the frame that shows it; nothing is asked of a web view.

- The renderer: `c/ideil_gui_math.m` (an offscreen `WKWebView` running KaTeX), `vendor/katex/page.html`,
  `katex.min.js`, `katex.min.css`; the WebKit scale hook for it in `c/ideil_gui_scale.c`; the keyed bitmap draws of
  `c/ideil_gui_imgmem.c` (it keeps the store of LeAnTeX's path masks, chrome op 14).
- The protocol: `Ideil.UI.MathImg` (keys, `pending` / `ready` / `failed`, result lines), `State.mathRequests` /
  `mathResults`, `Backend.mathAvailable` / `mathRender` / `mathPoll`, `IdeilGui.Raylib.katexDir`, the stub's renderer.
- The state: `State.mathRender`, `mathImgs`, `mathPrev`, `mathEngine` and `MathEngine`; `TexMath.Laid.exact` (read only
  by the `auto` routing); the hover's `Item.image` and `Flow.formulas`, the infoview layout's `Lay.formulas` (the lists
  the shell asked bitmaps for); `ImageSrc.mem` with `ImageDraw.place` and `clip` (an `ImageDraw` is an image file now).
- The routing: `texDrawn?`, `texError?`, `mathLook?` and `mathCounts` answer from LeAnTeX alone; the bitmap branches of
  the editor's rows and blocks, `mathOverRow` and the hover are gone.

What stays: KaTeX's twenty woff2 fonts and KaTeX's `LICENSE` in `vendor/katex/` and `Contents/Resources/katex/`
(LeAnTeX draws in the fonts; the MIT notice covers the KaTeX-derived layout compiled into the app), the fonts' OFL text
and the Credits line; the stored reference shots of `tests/gui/math_parity.sh` with their `SOURCE.txt`; web tabs, which
carry their own KaTeX; the terminal UI.

No formula a user could read before turns into its source: every formula LeAnTeX rejects KaTeX rejects with the same
message (QA-TX's answer 1, LeAnTeX's parity report), and since FX-TX LeAnTeX draws the formulas whose glyphs KaTeX's
fonts lack at the advance of the font that draws them.

## 2. Defaults taken, pending the owner's review

1. **`IDEIL_MATH_ENGINE` and `IDEIL_KATEX` are gone.** Neither is read; a value still set is ignored. The test harness
   no longer sets them (`scripts/gui-smoke.sh`'s `m1_math`). `IDEIL_MATH_TRACE` (the web view's latency lines) went
   with the renderer. Alternative: keep `IDEIL_KATEX` as the fonts' directory; no flow used it that way, and the fonts
   are found next to the app or in the source tree as the codicons are.
2. **`tests/gui/math_parity.sh --regen` refuses** (exit 2) and prints `tests/fixtures/math/katex-ref/SOURCE.txt`: the
   references were shot with KaTeX in IDEiL's web view; new ones need KaTeX 0.19.1 in a browser outside IDEiL.
3. **The 1× rule stays for LeAnTeX's formulas**: an inline formula that would have to shrink below 70 % to fit its row
   on a 1× display keeps the Unicode approximation (`State.mathTooTall`), as it did for bitmaps; at 2× it is drawn
   shrunk. Alternative: draw it shrunk at 1× too (a fraction 6 pixels high). The rule's check moved onto LeAnTeX
   (`R6F1Fixes: QA9-107 …`, a four-row matrix).
4. **The `math` probe** prints `ready R failed F drawn D` (the formulas LeAnTeX laid out and rejected, the formulas
   drawn this frame); `pending` is gone (always 0). The flows that waited on `pending 0` wait on `ready` or
   `failed 0`.
5. **`m1_math`** runs on LeAnTeX with the engine off: the inline formula and the one-line display block drawn, the
   source hidden, a press on `@math:0` reveals the source. It no longer shows the GUI's Unicode approximation, which
   the GUI draws only for the 1× rule above (the terminal's is `101_math_tui`).

## 3. Measured

The product bundle, built the same way from the base commit and from this branch (`--no-docs --no-generator`: the
manual's API pages still name the removed declarations until the documentation package updates them, and the
generator is unchanged): see the status file for the numbers and the provenance line.
