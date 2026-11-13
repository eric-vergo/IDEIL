# WP7-DOC2: KaTeX font licence in the third-party notices

Status: notices corrected; gate run in progress (see the end of this file for the result).

## What the sources say

- The 20 vendored `vendor/katex/fonts/*.woff2`: name table (name IDs 0, 13, 14), decoded with a short
  Node script over the WOFF2 container (Brotli stream, then the `name` table). All 20 state the SIL Open
  Font License 1.1, "Copyright (c) 2009-2010, Design Science, Inc. (<www.mathjax.org>) / Copyright (c)
  2014-2018 Khan Academy (<www.khanacademy.org>), with Reserved Font Name KaTeX_<Family>."
- KaTeX at the `v0.19.1` tag: `LICENSE` (identical to `vendor/katex/LICENSE`, MIT) and `README.md` ("KaTeX
  is licensed under the MIT License"); the `fonts/` folder holds only ttf, woff and woff2 files, no
  separate font licence. So the repository's own statement covers the code; the fonts' own metadata
  states the OFL.
- Manual's KaTeX 0.16.22 fonts (Verso's vendored copy): same notice on `KaTeX_Main-Regular`.
- Codicons: `codicon.ttf` name table carries no copyright or licence field (family, version 1.15,
  description, fontello URL). Licence as the repository states it (microsoft/vscode-codicons `main`
  README: CC BY 4.0 for content, MIT for code; its `LICENSE` is identical to the vendored one). Not changed.
- Other fonts or icon sets under `vendor/` and `mac/`: none (`mac/IDEiL.icns` and `logo.png` are IDEiL's).

## Changed

`vendor/licenses/KaTeX-fonts-OFL-1.1.txt` (new), `docs/THIRD-PARTY.md`, `mac/Credits.html`,
`vendor/README.md`, `vendor/licenses/README.md`, `manual/Manual/Licences.lean`, `docs/PURITY.md` row
(fonts: OFL-1.1) and the regenerated `manual/Manual/NonLean.lean`, a comment in `scripts/bundle-app.sh`.

Gate: QA PASS (quick) at cae75061.
Main merged (no overlapping files); lake build --wfail, purity ledger, brand, style and docs-build re-run: PASS.
