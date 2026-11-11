# WP6-F1: the math preview is on by default

**Context.** PLAN-6 kept `mathPreview` off until QA-1 passed. QA-1 found the renderer ready (crisp at
2×, on the baseline, right size and colour in both themes, keystroke frame unchanged: 17.06 ms on vs
17.15 ms off) and one blocker, QA9-101 (abbreviations rewrote TeX typed into every delimiter but a
single `$…$`). F-1 fixed QA9-101 from the math scanner (`docs/decisions/WP6-F1-tex-guard.md`) and
the P3/P4 rows around it (1× fractions, the slack cell, the doubled `KaTeX:` prefix, the terminal
approximations).

**Decision.** The app starts with the preview on in both shells: `State.mathPreviewDefault = true` is
the value when the UI config has no `mathPreview` key (`App` start-up, `State.withConfig`), and the
config writes the key only when it differs from that default (`RunBounds`). Kept: the setting
(`mathPreview = on|off`), the command (Lean: Toggle Math Preview), and `IDEIL_MATH_PREVIEW=on|off`
for one run (never saved).

A bare `State` (the unit and stub tests' states) keeps the field's own default (off), so the existing
stub checks still describe the editor without the preview, and the math checks turn it on as before.

**Tests and harnesses.**
- `R6M1Math: R6M1 config: default on, written once toggled off, read back` (no key → on; toggled off
  → `mathPreview = off` written and read back; `mathPreview = off` in the file → off).
- The pty harness and the scripted GUI runs start the real binaries, so they run with the preview on
  unless a test sets `IDEIL_MATH_PREVIEW`. Their results with the new default are in
  `docs/status/WP6-F1.md` (acceptance).
