# vendor/

Third-party files IDEiL carries, each tracked by git with its licence.

The second checker is not vendored: the re-check after a save runs `con-leche` from the Lean 4.36.0 toolchain's `bin/`, the program whose size and SHA-256 IDEiL's build records (`Ideil/Kernel/CheckerPins.lean`; `docs/design/second-checker.md`). The proofs gate exports with the toolchain's `leanexport` and checks with the same `con-leche`.

- `codicons/` (microsoft/vscode-codicons, npm `@vscode/codicons` 0.0.46-24): the Codicons icon font (`codicon.ttf`) and its CSS, unchanged copies with their licences (CC BY 4.0 / MIT). Vendored and tracked by git, not cloned by `bootstrap.sh`. `scripts/gen-codicons.py` turns the CSS into `Ideil/UI/Codicon.lean`. See `vendor/codicons/README.md` and `docs/THIRD-PARTY.md`.

- `katex/` (KaTeX v0.19.1; code MIT, fonts SIL OFL 1.1: `licenses/KaTeX-fonts-OFL-1.1.txt`): the fonts the GUI
  draws math in (the woff2 fonts and KaTeX's `LICENSE`, unchanged copies; the formulas are laid out by LeAnTeX,
  `Ideil/UI/TexMath.lean`). Vendored and tracked by git. Version, hashes and how to update: `docs/THIRD-PARTY.md`.

- `vscode-theme/`: the VS Code colours of IDEiL's theme slots, one snapshot per VS Code
  version (`vscode-<version>.json`: per preset, the value and source of every key the slot mapping
  uses), extracted from the installed VS Code by `python3 -I scripts/gen-theme-vscode.py --refresh`.
  `scripts/gen-theme-vscode.py` generates `Ideil/UI/ThemeVsCode.lean` from the snapshot named
  `PRODUCT` in the script (1.146.0); qa stage `theme-sync` checks the two agree. Tracked by git.
  Licence: MIT (Microsoft), `vscode-theme/LICENSE`, `docs/THIRD-PARTY.md`. Design:
  `docs/design/theme-designer.md`.
