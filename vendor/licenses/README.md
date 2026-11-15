# Licence texts shipped with IDEiL

The licence texts and notices of IDEiL and of the third-party software and data the app bundle
contains, as files. `scripts/bundle-app.sh` copies this folder to `IDEiL.app/Contents/Resources/licenses/`,
and the manual's site carries it as `licenses/` (`manual/Main.lean`), where the manual's *Licences*
page links each file. `bundle-app.sh --test` checks that both copies are complete and that every
file here is still identical to its source when that source is in this repository.
`docs/THIRD-PARTY.md` says what each component is, where it comes from and what it is used for; this
folder only holds the texts. The texts are reproduced unchanged; a short heading line says where an
excerpt comes from when the text is a notice taken out of a source file.

| File | Component | Ships in | Source of the text |
|---|---|---|---|
| `IDEiL-Apache-2.0.txt` | IDEiL | everything | `LICENSE` of this repository (checked identical) |
| `Lean-4-Apache-2.0.txt` | Lean 4 runtime and libraries | `IDEiL`, `ideil-engine` | the toolchain's `LICENSE` (Lean v4.35.0) |
| `Lean-4-bundled-LICENSES.txt` | what the Lean toolchain bundles, among it GMP's GNU LGPL v3 | `IDEiL`, `ideil-engine` | the toolchain's `LICENSES` (Lean v4.35.0) |
| `GNU-GPL-3.0.txt` | the GNU GPL v3, which the LGPL v3 (GMP) refers to | — | <https://www.gnu.org/licenses/gpl-3.0.txt>, 2026-11-12 |
| `mimalloc-MIT.txt` | mimalloc (the Lean runtime's allocator) | `IDEiL`, `ideil-engine` | <https://github.com/microsoft/mimalloc> `LICENSE` (master), 2026-11-12 |
| `libuv-MIT.txt` | libuv (the Lean runtime's event loop) | `IDEiL`, `ideil-engine` | <https://github.com/libuv/libuv> `LICENSE` (v1.x), 2026-11-12 |
| `lean4lean-Apache-2.0.txt` | lean4lean | `IDEiL`, `ideil-engine` | `vendor/lean4lean/LICENSE` (checked identical when present) |
| `raylib-zlib.txt` | raylib 6.2 | `IDEiL` | Homebrew's raylib 6.2 `LICENSE` |
| `GLFW-zlib.txt` | GLFW (in raylib) | `IDEiL` | raylib 6.2 `src/external/glfw/LICENSE.md` |
| `stb-MIT-or-public-domain.txt` | stb_image, stb_image_write, stb_image_resize, stb_rect_pack, stb_truetype (in raylib) | `IDEiL` | raylib 6.2 `src/external/stb_image.h`, its licence block |
| `QOI-MIT.txt` | QOI image format (in raylib) | `IDEiL` | raylib 6.2 `src/external/qoi.h` notice; <https://github.com/phoboslab/qoi> `LICENSE` |
| `sdefl-sinfl-MIT-or-public-domain.txt` | sdefl / sinfl (in raylib) | `IDEiL` | raylib 6.2 `src/external/sdefl.h`, its licence section |
| `rprand-zlib.txt` | rprand (in raylib) | `IDEiL` | raylib 6.2 `src/external/rprand.h`, its licence notice |
| `Codicons-CC-BY-4.0.txt` | Codicons icon font | `Contents/Resources/codicon.ttf` | `vendor/codicons/LICENSE` (checked identical) |
| `Codicons-code-MIT.txt` | Codicons code and CSS | (the icon names in IDEiL's table) | `vendor/codicons/LICENSE-CODE` (checked identical) |
| `KaTeX-MIT.txt` | KaTeX 0.19.1's code, whose layout the app's math is ported from (LeAnTeX); KaTeX 0.16.22's code in the manual is under the same MIT licence | `IDEiL` (the ported layout), `Contents/Resources/katex/`, the manual | `vendor/katex/LICENSE` (checked identical) |
| `KaTeX-fonts-OFL-1.1.txt` | the KaTeX fonts (0.19.1 in the app, 0.16.22 in the manual): SIL Open Font License 1.1 | `Contents/Resources/katex/fonts/`, the manual | the notice from the fonts' name tables (name IDs 13 and 14), then <https://openfontlicense.org/documents/OFL.txt>, 2026-11-12 |
| `VS-Code-MIT.txt` | Visual Studio Code's theme colours | `IDEiL` (compiled presets) | `vendor/vscode-theme/LICENSE` (checked identical) |
| `vscode-lean4-Apache-2.0.txt` | vscode-lean4 (Unicode abbreviations, infoview colours) | `IDEiL`, `ideil` | the Apache 2.0 text quoted in `docs/THIRD-PARTY.md` |
| `Verso-Apache-2.0.txt` | Verso (the manual's generator and page assets) | the manual | Verso's `LICENSE` (the `eric-vergo` fork, `sbs`) |
| `marked-MIT.txt` | marked (the manual's hovers) | the manual | Verso `vendored-js/marked/LICENSE.md` |
| `Popper-MIT.txt` | Popper (the manual's hovers) | the manual | Verso `vendored-js/popper/LICENSE.md` |
| `Tippy-MIT.txt` | Tippy.js (the manual's hovers) | the manual | Verso `vendored-js/tippy/LICENSE` |
| `elasticlunr-MIT.txt` | elasticlunr (the manual's search) | the manual | Verso `vendored-js/elasticlunr/elasticlunr.js`, its notice |
| `Verso-search-box.txt` | fuzzysort and the W3C combobox example (the manual's search box) | the manual | the site's `-verso-search/licenses.md`, as Verso writes it |
| `Lean-Language-Reference-Apache-2.0.txt` | The Lean Language Reference (4.35.0): Apache License 2.0 at repository level; the prose is not licensed separately | `Contents/Resources/books/reference/` | `leanprover/reference-manual` `LICENSE` at tag `v4.35.0` (checked identical to the source `scripts/books-build.sh` built from) |
| `Source-Sans-3-OFL-1.1.txt` | Source Sans 3 (Adobe; the Reference's text face): SIL Open Font License 1.1 | `Contents/Resources/books/reference/static/fonts/source-sans/` | that folder's `LICENSE.md` (checked identical) |
| `Source-Serif-OFL-1.1.txt` | Source Serif (Adobe; the Reference's headings): SIL Open Font License 1.1 | `Contents/Resources/books/reference/static/fonts/source-serif/` | that folder's `LICENSE.md` (checked identical) |
| `Source-Code-Pro-OFL-1.1.txt` | Source Code Pro (Adobe; the Reference's code): SIL Open Font License 1.1 | `Contents/Resources/books/reference/static/fonts/source-code-pro/` | that folder's `LICENSE.md` (checked identical) |
| `Noto-Sans-Mono-OFL-1.1.txt` | Noto Sans Mono (the Noto Project Authors; the Reference's code fallback): SIL Open Font License 1.1 | `Contents/Resources/books/reference/static/fonts/noto-sans-mono/` | that folder's `OFL.txt` (checked identical) |
| `Verso-Blueprint-Apache-2.0.txt` | verso-blueprint (the blueprint site generator, `vbp`): Apache 2.0 as its source files' notice states; the repository has no licence file | `Contents/Frameworks/libideil_vbp.dylib` | the notice of its source files, then SubVerso's `LICENSE` (the Apache 2.0 text) |
| `SubVerso-Apache-2.0.txt` | SubVerso (in the generator) | `libideil_vbp.dylib` | the `subverso` fork's `LICENSE` at the generator's pin (`generator/lake-manifest.json`) |
| `Verso-Slides-Apache-2.0.txt` | verso-slides (in the generator) | `libideil_vbp.dylib` | verso-slides' `LICENSE` at the generator's pin |
| `Illuminate-Apache-2.0.txt` | Illuminate (in the generator) | `libideil_vbp.dylib` | Illuminate's `LICENSE` at the generator's pin |
| `New-Computer-Modern-License.txt` | New Computer Modern 8.1.1 (Antonis Tsolomitis): five of its font files, unmodified, which the generator typesets formulas with (`NewCMMath-Book`, `NewCMMath-Bold`, `NewCM10-Book`, `NewCM10-BookItalic`, `NewCM10-BoldItalic`; all under the GUST Font License) | `Contents/Resources/fonts/newcomputermodern/` | the package's `License.txt` as LeAnTeX's `fonts/newcomputermodern/` holds it (checked identical at the generator's pin) |
| `LPPL-1.3c.txt` | the LaTeX Project Public License 1.3c, which the GUST Font License is (with a request to rename modified fonts; <http://tug.org/fonts/licenses/GUST-FONT-LICENSE.txt>) | — | LeAnTeX's `fonts/LPPL-1.3c.txt`, copied from TeX Live (checked identical at the generator's pin) |
| `MD4Lean-MIT.txt` | MD4Lean (in the generator) | `libideil_vbp.dylib` | MD4Lean's `LICENSE` at the generator's pin |
| `md4c-MIT.txt` | md4c (in MD4Lean) | `libideil_vbp.dylib` | MD4Lean's `md4c/LICENSE.md` |
| `D3-ISC.txt` | D3 7.9.0 (the generated sites' graph) | `libideil_vbp.dylib`, the sites it writes | verso-blueprint `static-web/vendor/d3/LICENSE` |
| `d3-graphviz-BSD-3-Clause.txt` | d3-graphviz 5.6.0 (the generated sites' graph) | `libideil_vbp.dylib`, the sites it writes | verso-blueprint `static-web/vendor/d3-graphviz/LICENSE` |
| `hpcc-js-wasm-Apache-2.0.txt` | @hpcc-js/wasm 2.20.0 (in d3-graphviz) | `libideil_vbp.dylib`, the sites it writes | verso-blueprint `static-web/vendor/d3-graphviz/LICENSE-hpcc-js-wasm` |
| `Graphviz-EPL-1.0.txt` | Graphviz 12.1.0 compiled to WebAssembly (in @hpcc-js/wasm); its source code is at <https://gitlab.com/graphviz/graphviz>, tag `12.1.0` | `libideil_vbp.dylib`, the sites it writes | verso-blueprint `static-web/vendor/d3-graphviz/LICENSE-graphviz` |
| `Expat-MIT.txt` | Expat (in the Graphviz WebAssembly module) | `libideil_vbp.dylib`, the sites it writes | verso-blueprint `static-web/vendor/d3-graphviz/LICENSE-expat` |
| `reveal.js-MIT.txt` | reveal.js 5.1.0 (in verso-slides) | `libideil_vbp.dylib` | verso-slides `vendor/reveal.js/LICENSE` |
| `highlight.js-BSD-3-Clause.txt` | highlight.js theme styles (in verso-slides) | `libideil_vbp.dylib` | verso-slides `vendor/highlight.js/LICENSE` |
| `Source-Sans-Pro-OFL-1.1.txt` | Source Sans Pro (Adobe; a reveal.js theme font in verso-slides): SIL Open Font License 1.1 | `libideil_vbp.dylib` | verso-slides `vendor/reveal.js/dist/theme/fonts/source-sans-pro/LICENSE` |

To update: copy the new text over the file (or re-extract the excerpt), update the date or version
above and in `docs/THIRD-PARTY.md`, and run `bash scripts/bundle-app.sh --test`.
