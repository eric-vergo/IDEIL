# WP7-TR7: the trust prompt, the banner, and no site from an untrusted folder

## Problem
TR6 put workspace trust's model, store and chokepoint in place with nothing that asks the user. PLAN-7 TR7 asks for
a dialog drawn by IDEiL on the first open of a folder that is not trusted ("This folder can run code when IDEiL
checks it", **Trust** / **Stay restricted**), loose files the same per file, a banner with a Trust action for the
restricted state, the terminal UI asking on its message line, Trust starting the engine and git at once, and no
migration of recent projects. The owner's decisions shape it: 4 (a prompt per new folder), 26 (no migration; no trust
record without an answer), 66 (the folder checked is where the code runs and the prompt names it), 67 (a trusted
folder covers everything below it), 69 (Delete to the Trash, links in the browser and the terminal's viewer keep
working; trust off keeps TR2's submodule rule) and 68, which reverses a default TR6 took: restricted mode serves and
shows no site built inside the folder at all.

## What the prompt names and records
| option | for | against |
|---|---|---|
| the opened folder (VS Code) | what the user picked | the checks are made on the Lake root and the repository top (TR6, decision 66): trusting a subfolder would not let the project's lakefile run, and the prompt would come back |
| **the subjects of the checks: the Lake project's root and the repository's top of a folder, the Lake root (else the file) of a Lean file, one per path** (chosen) | the answer is exactly what the checks read; the prompt says what each one is ("Lake project: /…", "Git repository: /…"); decision 66 | a folder above the opened one can appear in the prompt |

A folder with neither a lakefile nor a `.git` at or above it runs nothing of its own, so opening it asks nothing; a
Lean file opened in it asks for itself (the engine would run it).

## When it asks
| option | for | against |
|---|---|---|
| at each place that opens a folder or a file (`setWorkspace`, the start, Open File, …) | explicit | many places, and a new one would be missed |
| **an update hook** (`trustKick`): a check whenever the workspace root or the active Lean file differs from the last one checked; the prompt once nothing else is on screen | one place; covers the start, Open Folder, Open Recent, the Welcome page, the tree's Open as Workspace, a tab switch to a file of another project | a check per new active file (a small file read and a `realpath`) |

With trust off (`IDEIL_TRUST=off`, and unset until TR8 switches it on) the hook does nothing, so every suite that
does not set `IDEIL_TRUST` is unchanged.

## The banner
| option | for | against |
|---|---|---|
| a status bar item only | no layout change | the plan asks for a banner; a status item is easy to miss |
| a toast | no layout change | transient; covers the editor |
| **a row under the title bar across the window** (`Layout.banner`; pixels: VS Code's 26 point banner part), with **Trust…** and a close button | VS Code's restricted-mode banner; both front ends; the cells and the pixel band share one mouse rule | one more row in the layout (shifted as the command bar shifts the rest; nothing changes while it is not shown) |

## Where decision 68 is enforced
| option | for | against |
|---|---|---|
| only the shell (`runJob` refuses `serveSite`) | one chokepoint | the user sees a failure message, not the way to the site |
| **both: the pure model classifies serving as the effect `site`, refused by `allowed .restricted` (the shell refuses it at `runJob`), and the blueprint's entry points refuse first and open the prompt, keeping the open for after Trust** | the model states it (TR12 can prove it); the refusal leads to one press; a refusal from the shell (the check not answered yet) leads to the same prompt | two places consult it |

Every way to the site goes through `openSite` (Open, Open in Web View, Open in Browser, Reveal in Blueprint, Ready to
Prove, the terminal's viewer) or `buildAndServe`, which are gated. Sessions keep text tabs only, so no web tab of a
site is restored. IDEiL's own manual (`serveDocs`) stays in process work and is served in any mode.

## After Trust
The answer sets the subjects trusted in the reducer, asks for the checks again, and sends `Cmd.docSwitched`: the
engine bridge's start path (`onDocSwitched`) runs again for the active tab and starts the engine, and `gitKick` asks
for a git status after a `docSwitched`. `EngineBridge.lean` needed no change.

## Defaults taken, pending the owner's review
1. The prompt's selection starts on **Stay restricted** (Enter alone never trusts); Esc is Stay restricted. VS Code's
   dialog focuses its trust button.
2. The terminal UI shows the same dialog as the app (its confirmations are dialogs too) and its message line asks the
   same question in one line, rather than a message-line-only question.
3. **Stay restricted** is remembered for the session only (no record is written, decision 26): the next start asks
   again. The banner's close button hides it for the session; `Workspace: Manage Trust…` asks again.
4. A folder that is neither in a Lake workspace nor in a repository asks nothing; its loose Lean files ask one by one
   as they become active.
5. The banner's **Trust…** opens the prompt (two presses to trust) rather than trusting at once; a refused site opens
   the prompt directly (one press).
6. There is no menu entry for `Workspace: Manage Trust…`; it is in the command palette and behind the banner.

## References
- `docs/PLAN-7.md` TR7; `docs/decisions/WP7-TR6-workspace-trust.md`; `docs/research/round7/SECURITY.md` S-1.
- `Ideil/UI/TrustState.lean`, `TrustPolicy.lean`, `TrustPrompt.lean`, `RunTrust.lean`, `PxTrust.lean`,
  `Ideil/Project/Trust.lean` (`subjectsOf`); `LeanTests/TrustPrompt.lean`, `tests/scenarios/112_trust_prompt.txt`,
  `tests/gui/t1b.sh` flow `trust`.
- VS Code: `src/vs/workbench/contrib/workspace/browser/workspace.contribution.ts` (the trust dialog and the
  restricted-mode banner), `src/vs/workbench/browser/parts/banner/bannerPart.ts` (the banner's 26 pixel height).
