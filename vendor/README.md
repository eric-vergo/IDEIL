# vendor/

Third-party sources cloned by `scripts/bootstrap.sh` (ignored by git). Patches we carry live in `vendor/patches/`.

- `lean4lean/` (digama0/lean4lean): Lean-written kernel. Used as a Lake path dependency for the in-process kernel route (WP-07). Pinned to upstream commit `67f63b0` (toolchain v4.33.0-rc2). `patches/lean4lean.patch` bumps it to v4.35.0, fixes the primitive recognizer for 4.35's structure-based `Decidable`, and drops the Batteries requirement (only the `Lean4Lean` library and the `lean4lean` exe build; `Lean4Lean.Theory`/`Verify` still need Batteries). See `docs/decisions/WP-07-lean4lean-port.md`. After changing the clone, regenerate the patch with `git -C vendor/lean4lean add -N <new files> && git -C vendor/lean4lean diff > vendor/patches/lean4lean.patch`.

Binaries we do not vendor because the Lean 4.35.0 toolchain bundles them in `bin/`: `con-leche`, `con-ron`, `nanoda_bin`, `lean4lean` (binary), `leanchecker`, `leanchecker-paranoid`, `leanexport`.

- `codicons/` (microsoft/vscode-codicons, npm `@vscode/codicons` 0.0.46-24): the Codicons icon font (`codicon.ttf`) and its CSS, unchanged copies with their licences (CC BY 4.0 / MIT). Vendored and tracked by git, not cloned by `bootstrap.sh`. `scripts/gen-codicons.py` turns the CSS into `Ideil/UI/Codicon.lean`. See `vendor/codicons/README.md` and `docs/THIRD-PARTY.md`.

- `katex/` (KaTeX v0.19.1, MIT): the GUI's math typesetting (`katex.min.js`, `katex.min.css`, the woff2 fonts,
  `LICENSE`), unchanged copies, plus IDEiL's `page.html` (the offscreen renderer's page,
  `c/ideil_gui_math.m`). Vendored and tracked by git. Version, hashes and how to update: `docs/THIRD-PARTY.md`.
