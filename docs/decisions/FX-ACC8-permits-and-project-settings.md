# FX-ACC8: who a running lookup asks, and what a check without the project's settings may show

Two defects of one class met in the final acceptance of round 8 and in the review before the release: a file
was elaborated without the options its project sets, and nothing said so. This record gives the rules that
replace what allowed them. It extends `WP8-FX-V-verdicts-and-permits.md` (§1 "the inputs are confirmed", §2
the permit, §3 "a Lake lookup ends when trust is taken back").

## 1. A running process asks the authority that started it

**What was wrong.** A Lake lookup (`lake setup-file`, `lake env`) re-asked the process's trust decision every
quarter of a second and ended on a refusal, whatever had made its permit. The `ideil-engine` program's permit
for a file named on its command line is its own invocation (`Permit.ofInvocation`); the trust store never
allowed it and does not list the folder, so every command-line lookup longer than 250 ms was ended, reported
as "took longer than its 30 s limit", and the file elaborated without the project's options. A small project's
lookup ends inside 250 ms, which hid it from the fixtures.

**The rule.** A permit records how it was made: by the trust decision, with the path the decision was asked
about, or by the process's own invocation. A process that outlives its start asks
`Ideil.Rt.Permit.stillHeld`, which goes to that same authority and to no other:

- a permit of the trust decision asks the decision again, about the same path and effect. Stop Trusting ends
  the lookup within a quarter of a second, as before;
- a permit of the invocation stands while the process runs. A worker is ended by its supervisor when trust is
  taken back (the supervisor holds a permit of the decision and asks it before every start); a command line is
  the user's own order for that file, as `lean FILE` is, and nothing the editor's trust store says applies to
  it.

`runWithTimeout` returns how the child ended (`RunEnd`: exited, timed out, stopped with the refusal), and the
three are never folded into one: a stopped lookup's warning says "was stopped before it answered" with the
refusal, never the limit.

**Alternatives weighed.** Leaving the re-check out for the engine program by a flag at the call site (the
caller would then decide what the permit means, which is what the type exists to prevent); making the engine
program read the trust store for command-line files (a command line would stop working in every folder the
editor was never opened in, and a script would have to write trust records to check a file); removing the
re-check (Stop Trusting would no longer end a lookup that runs).

**What an explicit command line carries.** A file named on `ideil-engine`'s command line is elaborated on the
invocation's authority, with Lake's lookup for it. The folder commands (`--auto-blueprint DIR`, `--code-site
DIR`, `--create-blueprint DIR`) keep asking the trust decision, as before: they write into the project and
generate a site from it.

## 2. A check without the project's settings is never a positive mark

**What was wrong.** When Lake gave no answer for a file (an import edited and not rebuilt, so `lake --no-build
setup-file` exits 3; a lookup over its limit; a failed or stopped lookup; unreadable output), the engines
started anyway, with Lake's `LEAN_PATH` and no options, and the editor treated the finished check like any
other. In a project with `autoImplicit = false` a file that only elaborates with it on reached the double
tick, on the tab and in the gutter, while `lake build` rejected it; `ideil-engine --check` printed "accepted".
The same held for a file started from the project record (it runs with the options of the file that filled
the record) whose own answer then came back as a warning.

**The rule.** "The setup is the file's own" is a fact carried as data beside "the inputs are confirmed":
`ProjectInfo.check?` (the file's own answer is still to come) and `ProjectInfo.warning?` (Lake gave no
answer). While the answer is to come the file is still being checked (`⟳`, the engine item `⟳ [awaiting
Lake]` once the engine itself has finished): nothing is `ready` before Lake confirmed the options. When Lake
gave no answer, the bridge reports a finished check as `EngineRun.noProject why`, never as `ready`:

| Place | Shown |
|---|---|
| Tab | `L?` (a question mark in the window), dimmed; its errors still as errors (`⊗N`) |
| Gutter | errors, `sorry` and warnings; no dash and no tick |
| Engine item | `idle [no project settings]`, in the warning slot |
| Kernel and check items | `- (no project settings)` where the label would hold a tick |
| Message line | Lake's reason, once (`project: …`) |
| `ideil-engine` queries | the answer, two `project:` lines on standard error, exit status 3 |
| `ideil-engine --check`, `--kernel-check`, `--export` | no verdict; `--check` exits 3, the others 2 |

Restart Engine asks Lake again after any such answer (it did so only after a timeout); a build IDEiL ran
restarts the engine as before.

**The gutter's tick follows the engine item.** The extended oracle found the gutter keeping `✓✓` from the
check before while the engine checked the file again after a restart (which an import built again causes).
`Chrome.declMark` now shows the tick only while the document's engine item is `ready` for the text's current
generation.

**Alternatives weighed.** Not starting an engine at all when Lake gives no answer, as Lean's own server does
(it reports the failure at the import line and elaborates nothing). That is the cleaner rule and the larger
change: IDEiL shows the errors of a file in a project that is only partly built, and the terminal scenarios,
the manual's build passage and the first-open experience of an unbuilt project rest on it. Kept for the
owner's decision (below). Reporting `unconfirmed` (the existing question mark): its words say "it is checked
again when its tab is shown", which is false here. Hiding the diagnostics too: errors found without the
options are real problems far more often than not (a missing import), and bad news is not a positive mark.

**Limits.** An open tab whose import is edited later keeps its mark until its engine starts again (Lean would
still import the old file: `WP8-FX-V` §1). On the external engine (another toolchain) Lean's own server makes
the lookup, and IDEiL shows what it reports. `ideil-engine … --then FILE2` answers for FILE2 with FILE's
setup, as before.

## 3. The gates

The engine suite's deterministic check of this (`tests/engine/run.sh` lane `lookup`: a project whose every
Lake run takes over a second, in a folder no trust record covers; and a project whose import is not rebuilt)
runs in every batch gate (`batch-gate.sh` step `engine-lookup`). The whole engine suite stays the sentinel's:
its `watchdog` lane failed on this defect from the commit that introduced it, and no sentinel run fell between
that landing and the round's acceptance. `scripts/elab-parity.sh --gate` fails when the engine says it ran
without the project's options, instead of reporting only that the diagnostics differ.

## 4. lean4lean's replay is not the re-check

**What was wrong.** With `IDEIL_KERNEL=lean4lean` and the re-check switched off, a theorem proved from a
forged constant of an imported module showed the double tick, with the hover "a second checker (the lean4lean
replay), which accepted it". The replay covers the constants the open file's own commands add and starts from
the imports' compiled modules; the re-check exports the file's constants with their whole dependency closure.
Two checks of different reach shared one mark.

**The rule.** The double tick, the success colour and the words "accepted by a second checker" are the
re-check's alone. A passed replay is its own state: `K+` on the tab (a ring in the window), a ring beside the
declaration, `kernel: lean4lean replayed N (imports as given)` in the status bar, all dimmed, with a hover
that says the file's own declarations were replayed and that constants from imported modules are taken as
given. With the re-check's acceptance of the saved text the tick is shown as before, replay or not.

**Alternative weighed.** Extending the replay to the import closure: that is what the re-check does, in a
separate process and with a second implementation; a replay of Mathlib's closure in the engine's process after
every change is not the replay's purpose.

## Defaults taken, pending the owner's review

1. A file Lake gives no answer for is still elaborated, and shown with `L?` and no positive mark (the
   alternative: no elaboration at all, as VS Code's server does).
2. Errors found without the project's settings are shown as errors.
3. `ideil-engine` exits 3 for a query answered without the project's settings (it exited 0).
4. A file started from the project record counts as still being checked (`⟳ [awaiting Lake]`) until its own
   answer arrives (a moment in most projects, the length of one Lake lookup); it showed its marks as soon as
   the engine finished.
5. The terminal mark is `L?`; the window uses the question-mark icon it uses for "no longer confirmed", with
   its own hover text.
6. The replay's marks: `K+` in the terminal, a ring (`circle-large`) in the window and the gutter, the words
   "replayed N (imports as given)". `ideil-engine --kernel-check` keeps its own line (`kernel: lean4lean ✓ N`).
