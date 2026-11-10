# vendor/codicons/

The Codicons icon font used by VS Code (Microsoft vscode-codicons).

- npm package: `@vscode/codicons` 0.0.46-24 (fontVersion 1.15)
- Upstream: <https://github.com/microsoft/vscode-codicons>
- Downloaded: 2026-11-09
- `codicon.ttf` sha256: `3819e4ae4b87350e7c37a5d8f24e71ada2f1f2ee58f7ce5ebc1f88e3c8c38c80`
- Licences: the icons and font are CC BY 4.0 (`LICENSE`); the code, including the CSS, is MIT (`LICENSE-CODE`).
- `codicon.ttf`, `codicon.css`, `LICENSE` and `LICENSE-CODE` are unchanged copies of the files in the npm package (`dist/` for the first two).

To update: `npm pack @vscode/codicons@<ver>`, unpack it, copy `dist/codicon.ttf`, `dist/codicon.css`, `LICENSE` and
`LICENSE-CODE` here, then regenerate the Lean table:
`python3 -I scripts/gen-codicons.py vendor/codicons/codicon.css > Ideil/UI/Codicon.lean`
(also update the version, date and sha256 above, in `scripts/gen-codicons.py`, and in `docs/THIRD-PARTY.md`).
