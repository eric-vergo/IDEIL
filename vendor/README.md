# vendor/

Third-party sources cloned by `scripts/bootstrap.sh` (ignored by git). Patches we carry live in `vendor/patches/`.

- `lean4lean/` (digama0/lean4lean): Lean-written kernel. Used as a Lake path dependency for the in-process kernel route (WP-07). Pinned to upstream commit `67f63b0` (toolchain v4.33.0-rc2). `patches/lean4lean.patch` bumps it to v4.35.0, fixes the primitive recognizer for 4.35's structure-based `Decidable`, and drops the Batteries requirement (only the `Lean4Lean` library and the `lean4lean` exe build; `Lean4Lean.Theory`/`Verify` still need Batteries). See `docs/decisions/WP-07-lean4lean-port.md`. After changing the clone, regenerate the patch with `git -C vendor/lean4lean add -N <new files> && git -C vendor/lean4lean diff > vendor/patches/lean4lean.patch`.

Binaries we do not vendor because the Lean 4.35.0 toolchain bundles them in `bin/`: `con-leche`, `con-ron`, `nanoda_bin`, `lean4lean` (binary), `leanchecker`, `leanchecker-paranoid`, `leanexport`.

- `codicons/` (microsoft/vscode-codicons, npm `@vscode/codicons` 0.0.46-24): the Codicons icon font (`codicon.ttf`) and its CSS, unchanged copies with their licences (CC BY 4.0 / MIT). Vendored and tracked by git, not cloned by `bootstrap.sh`. `scripts/gen-codicons.py` turns the CSS into `Ideil/UI/Codicon.lean`. See `vendor/codicons/README.md` and `docs/THIRD-PARTY.md`.

- `katex/` (KaTeX v0.19.1; code MIT, fonts SIL OFL 1.1: `licenses/KaTeX-fonts-OFL-1.1.txt`): the GUI's math
  typesetting (`katex.min.js`, `katex.min.css`, the woff2 fonts, `LICENSE`), unchanged copies, plus IDEiL's `page.html` (the offscreen renderer's page,
  `c/ideil_gui_math.m`). Vendored and tracked by git. Version, hashes and how to update: `docs/THIRD-PARTY.md`.

- `vscode-theme/` (round 6 X2): the VS Code colours of IDEiL's theme slots, one snapshot per VS Code
  version (`vscode-<version>.json`: per preset, the value and source of every key the slot mapping
  uses), extracted from the installed VS Code by `python3 -I scripts/gen-theme-vscode.py --refresh`.
  `scripts/gen-theme-vscode.py` generates `Ideil/UI/ThemeVsCode.lean` from the snapshot named
  `PRODUCT` in the script (1.146.0); qa stage `theme-sync` checks the two agree. Tracked by git.
  Licence: MIT (Microsoft), `vscode-theme/LICENSE`, `docs/THIRD-PARTY.md`. Design:
  `docs/decisions/WP6-X2-theme-sync.md`.
