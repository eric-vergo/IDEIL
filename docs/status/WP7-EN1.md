# WP7-EN1 status: 4.36 toolchain, test project and lean-beam probe

Branch `wt-en1` in `../IDEIL-wt-en1`, from `e5c2be6d`. Model: Opus.

## Plan

1. Find the newest 4.36 release that ships lean-beam; install it with `elan toolchain install` beside 4.35.0
   (never `elan default`, never an override in the owner's folders); record the download size.
2. Fixture `tests/fixtures/beam436/` made with that toolchain's `lake new` (no Mathlib): a few modules with a
   theorem, a `sorry`, an error and cross-module references.
3. Probe lean-beam on an APFS copy of the fixture under `/tmp/en1-...`: how it starts, which requests it answers,
   framing, errors, start-up and per-request latency, memory. Probe script and transcripts committed under
   `docs/research/round7/en1/`.
4. `docs/decisions/WP7-EN1-lean-beam.md`: the interface contract EN2 implements, what Beam does not answer,
   what TR5 needs. Diff of IDEiL's toolchain files (none changed).
5. Gate: `lake build --wfail`, test executables, `bash scripts/qa.sh --quick`; main merged; rebuild.

## Steps

- [x] 1. Toolchain `leanprover/lean4:v4.36.0-rc2` installed (637,514,990-byte download, 3.0 GiB on disk);
      `~/.elan/settings.toml` unchanged
- [x] 2. Fixture `tests/fixtures/beam436/` (`066b52df`)
- [x] 3. Probe: CLI, LSP with the plugin, MCP, a killed worker; evidence committed
- [x] 4. Decision file drafted (`a61019f6`); timed numbers pending (timing lock held by FE3)
- [ ] 5. Gate: `qa.sh --quick` running; then main merged, rebuild

## Scratch outside the repository

`/tmp/en1-beam436` (fixture copy), `/tmp/en1-home` (scratch HOME), `/tmp/en1-new`, `/tmp/en1-web` (fetched Beam
docs), `/tmp/en1-cli`, `/tmp/en1-lsp*`, `/tmp/en1-mcp1`, `/tmp/en1-elan` (link test), `/tmp/en1-*.log`: removed at
the end. The toolchain `~/.elan/toolchains/leanprover--lean4---v4.36.0-rc2` stays (EN2, EN3, EN4, TR5 use it).
