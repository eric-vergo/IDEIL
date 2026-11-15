# WP8-FX-A: what a tab says about its file's check

## The problem

With the status bar hidden (the default) a Lean tab carries the bar's verdict. It read the engine label's text
and the diagnostics, so a kernel switched off (`kernel: NONE`), a verified re-check that rejected the file, or a
lean4lean replay still running all showed the green check (`docs/review/round8/REVIEW-RV-A.md`, F3).

## Alternatives

1. **Parse more of the labels** (`check: rejected`, `kernel: NONE`, `⟳`). Rejected: the labels are prose for
   people; every new wording would break the tab again, and the bar's own colours had the same blind spot
   (`check: rejected` was not drawn as an error).
2. **Send the facts as data with each label** (chosen). The engine bridge sets `EngineRun`, `KernelRun` and
   `CheckRun` wherever it sets a label (`EngineUpdate.engineRun`, `kernelRun`, `checkRun`); the tab state and
   the bar's item colours both read them, and the per-declaration kernel verdicts (`UIDeclStatus.kernel`).
3. **Render the labels from the data.** The labels carry details the data does not (times, counts, the
   checker's name); left for later, as it changes every label test.

## The states

| State | When (most urgent first) | GUI | Terminal | Colour |
|---|---|---|---|---|
| read-only | the file is read-only | lock | `RO` | icon |
| restricted | restricted mode | shield | `⊘` | warning |
| stopped | the worker stopped | circle-slash | `✗` | error |
| checking | elaborating (or a progress line) | sync | `⟳` | dim |
| errors | errors | the count | `⊗N` | error, label too |
| kernel rejected | a replay or the re-check rejected, or a declaration failed | error | `K✗` | error, label too |
| warnings | warnings only | the count | `⚠N` | warning, label too |
| kernel pending | a replay or the re-check is still to come | clock | `K⟳` | dim |
| not checked by a kernel | the kernel check is off, or the re-check declined or failed | unverified | `K-` | warning |
| passed | no problems and a kernel accepted it (inline, or a replay that passed) | check | `✓` | success |

## Defaults taken, pending the owner's review

- The error and warning colours are VS Code's; on some presets they reach 3:1 on the tab's background, not
  4.5:1 (Dark+ error 3.24, Light+ warning 3.12): checked at 3:1, the ratio for marks that are not body text.
- A re-check that is not available (the external engine, `n/a`) does not qualify a clean file: Lean's own
  kernel checked it inline.
