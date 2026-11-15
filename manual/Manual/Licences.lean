/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Licences" =>
%%%
tag := "licences"
file := "Licences"
htmlSplit := .never
%%%

IDEiL is released under the Apache License 2.0. The app contains third-party software and data
under their own licences; their texts are in the app, in `IDEiL.app/Contents/Resources/licenses`,
and here, one file each (the same files). The About panel ({menu}[IDEiL ▸ About IDEiL]) names
every component; {file}`docs/THIRD-PARTY.md` in IDEiL's source repository says where each comes from
and
what IDEiL uses it for.

* [`IDEiL-Apache-2.0.txt`](licenses/IDEiL-Apache-2.0.txt): IDEiL.
* [`Lean-4-Apache-2.0.txt`](licenses/Lean-4-Apache-2.0.txt): Lean 4 runtime and libraries.
* [`Lean-4-bundled-LICENSES.txt`](licenses/Lean-4-bundled-LICENSES.txt): what the Lean toolchain
  bundles, among it GMP's GNU LGPL v3.
* [`GNU-GPL-3.0.txt`](licenses/GNU-GPL-3.0.txt): the GNU GPL v3, which the LGPL v3 (GMP) refers
  to.
* [`mimalloc-MIT.txt`](licenses/mimalloc-MIT.txt): mimalloc (the Lean runtime's allocator).
* [`libuv-MIT.txt`](licenses/libuv-MIT.txt): libuv (the Lean runtime's event loop).
* [`lean4lean-Apache-2.0.txt`](licenses/lean4lean-Apache-2.0.txt): lean4lean.
* [`raylib-zlib.txt`](licenses/raylib-zlib.txt): raylib 6.2.
* [`GLFW-zlib.txt`](licenses/GLFW-zlib.txt): GLFW (in raylib).
* [`stb-MIT-or-public-domain.txt`](licenses/stb-MIT-or-public-domain.txt): stb_image,
  stb_image_write, stb_image_resize, stb_rect_pack, stb_truetype (in raylib).
* [`QOI-MIT.txt`](licenses/QOI-MIT.txt): QOI image format (in raylib).
* [`sdefl-sinfl-MIT-or-public-domain.txt`](licenses/sdefl-sinfl-MIT-or-public-domain.txt): sdefl /
  sinfl (in raylib).
* [`rprand-zlib.txt`](licenses/rprand-zlib.txt): rprand (in raylib).
* [`Codicons-CC-BY-4.0.txt`](licenses/Codicons-CC-BY-4.0.txt): Codicons icon font.
* [`Codicons-code-MIT.txt`](licenses/Codicons-code-MIT.txt): Codicons code and CSS.
* [`KaTeX-MIT.txt`](licenses/KaTeX-MIT.txt): KaTeX 0.19.1's code (math in the app); KaTeX 0.16.22's
  code in the manual is under the same MIT licence.
* [`KaTeX-fonts-OFL-1.1.txt`](licenses/KaTeX-fonts-OFL-1.1.txt): the KaTeX fonts (both versions),
  under the SIL Open Font License 1.1, with the copyright notice and Reserved Font Names the fonts
  state.
* [`VS-Code-MIT.txt`](licenses/VS-Code-MIT.txt): Visual Studio Code's theme colours.
* [`vscode-lean4-Apache-2.0.txt`](licenses/vscode-lean4-Apache-2.0.txt): vscode-lean4 (Unicode
  abbreviations, infoview colours).
* [`Verso-Apache-2.0.txt`](licenses/Verso-Apache-2.0.txt): Verso (the manual's generator and page
  assets).
* [`marked-MIT.txt`](licenses/marked-MIT.txt): marked (the manual's hovers).
* [`Popper-MIT.txt`](licenses/Popper-MIT.txt): Popper (the manual's hovers).
* [`Tippy-MIT.txt`](licenses/Tippy-MIT.txt): Tippy.js (the manual's hovers).
* [`elasticlunr-MIT.txt`](licenses/elasticlunr-MIT.txt): elasticlunr (the manual's search).
* [`Verso-search-box.txt`](licenses/Verso-search-box.txt): fuzzysort and the W3C combobox example
  (the manual's search box).
* [`Lean-Language-Reference-Apache-2.0.txt`](licenses/Lean-Language-Reference-Apache-2.0.txt): The
  Lean Language Reference (4.35.0), bundled in Help ▸ Documentation: the Apache License 2.0 of its
  repository, `leanprover/reference-manual`; the prose is not licensed separately.
* [`Source-Sans-3-OFL-1.1.txt`](licenses/Source-Sans-3-OFL-1.1.txt),
  [`Source-Serif-OFL-1.1.txt`](licenses/Source-Serif-OFL-1.1.txt),
  [`Source-Code-Pro-OFL-1.1.txt`](licenses/Source-Code-Pro-OFL-1.1.txt): Adobe's Source Sans 3,
  Source Serif and Source Code Pro (the Reference's faces), under the SIL Open Font License 1.1,
  with the notices and the Reserved Font Name the fonts state.
* [`Noto-Sans-Mono-OFL-1.1.txt`](licenses/Noto-Sans-Mono-OFL-1.1.txt): Noto Sans Mono (the
  Reference's code fallback), under the SIL Open Font License 1.1.
* [`Verso-Blueprint-Apache-2.0.txt`](licenses/Verso-Blueprint-Apache-2.0.txt): verso-blueprint, the
  blueprint site generator in the app: Apache 2.0, as its source files state (its repository has
  no licence file).
* [`SubVerso-Apache-2.0.txt`](licenses/SubVerso-Apache-2.0.txt),
  [`Verso-Slides-Apache-2.0.txt`](licenses/Verso-Slides-Apache-2.0.txt),
  [`Illuminate-Apache-2.0.txt`](licenses/Illuminate-Apache-2.0.txt): SubVerso, verso-slides and
  Illuminate, in the generator.
* [`New-Computer-Modern-License.txt`](licenses/New-Computer-Modern-License.txt): New Computer
  Modern 8.1.1 by Antonis Tsolomitis: the five font files the blueprint site generator typesets
  formulas with, unmodified (GUST Font License).
* [`LPPL-1.3c.txt`](licenses/LPPL-1.3c.txt): the LaTeX Project Public License 1.3c, which the GUST
  Font License is, with a request to rename modified fonts.
* [`MD4Lean-MIT.txt`](licenses/MD4Lean-MIT.txt), [`md4c-MIT.txt`](licenses/md4c-MIT.txt): MD4Lean
  and md4c, in the generator.
* [`D3-ISC.txt`](licenses/D3-ISC.txt),
  [`d3-graphviz-BSD-3-Clause.txt`](licenses/d3-graphviz-BSD-3-Clause.txt),
  [`hpcc-js-wasm-Apache-2.0.txt`](licenses/hpcc-js-wasm-Apache-2.0.txt): D3, d3-graphviz and
  @hpcc-js/wasm, the dependency graph's renderer in the sites the generator writes.
* [`Graphviz-EPL-1.0.txt`](licenses/Graphviz-EPL-1.0.txt): Graphviz 12.1.0, compiled to WebAssembly
  inside @hpcc-js/wasm, under the Eclipse Public License 1.0; its source code is at
  <https://gitlab.com/graphviz/graphviz> (tag `12.1.0`).
* [`Expat-MIT.txt`](licenses/Expat-MIT.txt): Expat, in the Graphviz WebAssembly module.
* [`reveal.js-MIT.txt`](licenses/reveal.js-MIT.txt),
  [`highlight.js-BSD-3-Clause.txt`](licenses/highlight.js-BSD-3-Clause.txt): reveal.js and
  highlight.js styles, which verso-slides compiles into the generator.
* [`Source-Sans-Pro-OFL-1.1.txt`](licenses/Source-Sans-Pro-OFL-1.1.txt): Source Sans Pro, the one
  reveal.js theme font in the generator. verso-slides' other theme fonts (League Gothic, Lato,
  Montserrat, Open Sans, News Cycle, Quicksand and Ubuntu) are left out of IDEiL's build of the
  generator; generated sites do not use them.

The Lean toolchain's `LICENSES` file covers what the Lean runtime links in, including the GNU
Multiple Precision Arithmetic Library (GMP) under the GNU Lesser General Public License version 3,
which in turn refers to the GNU General Public License version 3 (the separate file above). The
manual's own search box carries its licence notices in `-verso-search/licenses.md` as well. The
Reference is built by IDEiL's Verso pipeline from its repository's `v4.35.0` tag and uses the same
Verso assets as this manual; its fonts carry their licence files in its own `static/fonts` folders
too. Theorem Proving in Lean is not bundled (the Library links to it).

Books that the Library downloads (Mathematics in Lean) are not part of the app. Get shows the
book's licence (the Apache License 2.0 for Mathematics in Lean) before anything is downloaded, and
the book's own licence file is in its folder.
