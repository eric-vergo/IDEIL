# Night log

Resume protocol for a fresh session: read this file, then `docs/status/WP-*.md`, then `git log --oneline -20`. Toolchain lives at /opt/lean/lean-4.35.0-linux (rebuild with scripts/bootstrap.sh). Branch: claude/ideil-research-scope-az6yia. Two agent slots max.

## State

- Phase 0: toolchain installed (bundles con-leche, con-ron, nanoda_bin, lean4lean, leanchecker, leanexport in bin/); scaffold builds; node-pty, pexpect, pyte installed. Bundled `lean4lean` binary reports "incompatible header" on the toolchain's own oleans, so the kernel route will build lean4lean from source (WP-07).
- Slot A: WP-01 (dispatching)
- Slot B: WP-02 (dispatching)

## Decisions

See docs/decisions/.

## Timeline

- Phase 0 complete.
