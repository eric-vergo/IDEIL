# vendor/

Third-party sources cloned by `scripts/bootstrap.sh` (ignored by git). Patches we carry live in `vendor/patches/`.

- `lean4lean/` (digama0/lean4lean): Lean-written kernel. Used as a Lake path dependency for the in-process kernel route (WP-07). Its upstream pin is v4.33.0-rc2; our patch bumps it to v4.35.0.

Binaries we do not vendor because the Lean 4.35.0 toolchain bundles them in `bin/`: `con-leche`, `con-ron`, `nanoda_bin`, `lean4lean` (binary), `leanchecker`, `leanchecker-paranoid`, `leanexport`.
