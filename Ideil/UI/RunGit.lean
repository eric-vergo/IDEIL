/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore
import Ideil.UI.RunTree
import Ideil.UI.FileTree

/-!
# Git marks and commands: the reducer

`gitKick` runs after every event (`State.update`, next to `treeKick`). It sends
`AppJob.gitStatus` when a status is wanted (first frame, save / save all, the window regaining
the focus, F5 / "Sidebar: Refresh", "Git: Refresh", after a commit or stash) and none is in
flight; a status wanted while one is in flight is asked once more when it answers, so bursts
coalesce. Typing never wants one. Once the status is known it asks for the active document's
`git diff -U0 HEAD` when the file is modified / added / renamed and its hunks are not cached
(a tab switch thus diffs the new tab once); other files get empty hunks without a job.
`gitMsg` takes the answers (stale ids dropped). Commands: `gitCommit` (a prompt for the message,
then a commit of the active file only), `gitStash`, `gitRefresh`.

## References

* `docs/design/git-marks.md`: the git integration.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

/-- `s` with `f` applied to its git state. -/
def setGit (s : State) (f : GitState → GitState) : State := { s with git := f s.git }

/-- Ask for a new status (sent by the next `gitKick`). -/
def gitWant (s : State) : State := s.setGit fun g => { g with want := true }

/-- The documents' hunks after a status: files git has a diff for are asked again (`none`), the
others have none. -/
def gitResetHunks (s : State) : State :=
  s.mapAllDocs fun d =>  -- both editor groups
      let m := s.git.markOf (s.absPath d.doc.path)
      { d with gitHunks := if m.any (·.diffable) then none else some #[] }

/-- The status / diff jobs this state asks for; run after every event. -/
def gitKick (s : State) (e : Event) (cmds : Array Cmd) : State × Array Cmd := Id.run do
  if !s.git.enabled || s.tree.root.toString.isEmpty then return (s, #[])
  let mut s := s
  if cmds.any (fun | .save | .saveAs .. | .saveAll => true | _ => false) ||
      e matches .focus true then
    s := s.gitWant
  -- a command in the integrated terminal finished (the pty went idle: `git
  -- checkout`, `git stash pop`, …), or another tab came to the front
  if e matches .app (.ptyBusy _ false) || cmds.contains .docSwitched then
    s := s.gitWant
  let mut out : Array Cmd := #[]
  if s.git.want then
    match s.git.pending with
    | some _ => s := s.setGit fun g => { g with want := false, again := true }
    | none =>
      let id := s.git.nextId
      s := s.setGit fun g => { g with want := false, pending := some id, nextId := id + 1 }
      out := out.push (.io (.gitStatus id s.tree.root))
  -- the active document's hunks, once the status is known
  if s.git.pending.isNone && s.git.diffPending.isNone && s.cur.gitHunks.isNone then
    match s.git.root? with
    | none => pure ()
    | some root =>
      let p := s.absPath s.doc.path
      if (s.git.markOf p).any (·.diffable) then
        let id := s.git.nextId
        s := s.setGit fun g => { g with nextId := id + 1, diffPending := some (id, p) }
        out := out.push (.io (.gitDiff id root p))
      else s := s.modifyDoc fun d => { d with gitHunks := some #[] }
  return (s, out)

/-- The first non-blank line of a command's output. -/
def firstLine (out : String) : String :=
  ((out.splitOn "\n").find? (!·.trimAscii.isEmpty)).getD "" |>.trimAscii.toString

/-- `git commit`'s first line `[main c170035] subject` (also `[main (root-commit)
c170035] subject`) as `c170035 subject`; other text unchanged. -/
def commitSummary (line : String) : String :=
  if !line.startsWith "[" then line else
  match line.splitOn "] " with
  | head :: rest =>
    let sha := ((head.drop 1).toString.splitOn " ").getLastD ""
    s!"{sha} {"] ".intercalate rest}".trimAscii.toString
  | [] => line

/-- The git jobs' answers; `none` for other messages. -/
def gitMsg (s : State) (m : AppMsg) : Option (State × Array Cmd) :=
  match m with
  | .gitStatus id ans =>
    if s.git.pending != some id then some (s, #[]) else
    let g := s.git
    let g := { g with pending := none, diffPending := none, want := g.again, again := false }
    if ans.missing then
      -- no git on this machine: off for the session, quietly
      some
        ({ s with git :=
                    { g with enabled := false, root? := none, branch := "", marks := #[],
                             dirs := #[] } }, #[])
    else if !ans.ok then
      some
        ({ s with git := { g with root? := none, branch := "", marks := #[], dirs := #[] } }, #[])
    else
      let root := s.tree.root
      let g := { g with root? := some root, branch := ans.branch, marks := ans.entries,
                        dirs := Git.dirsOf root (ans.entries.map (·.1)),
                        dirMarks := Git.dirMarksOf root ans.entries }
      some ({ s with git := g }.gitResetHunks, #[])
  | .gitDiff id p hunks =>
    if (s.git.diffPending.map (·.1)) != some id then some (s, #[]) else
    let s := s.setGit fun g => { g with diffPending := none }
    some
      (s.mapAllDocs fun d => if s.absPath d.doc.path ==
        p then { d with gitHunks := some hunks } else d, #[])
  | .gitDone what code out =>
    let line := if code == 0 then firstLine out else Git.failReason out
    -- the `add` of the one-file commit answered: next, the commit of that file
    match what, s.git.commitAfterAdd with
    | "add", some (m, f) =>
      let s := s.setGit fun g => { g with commitAfterAdd := none }
      if code != 0 then some ({ s.gitWant with message := s!"Git add failed: {line}" }, #[]) else
      match s.git.root? with
      | some root =>
        some
          (s.setGit (fun g => { g with stagedForCommit := some f }),
            #[.io (.gitRun root #["commit", "-m", m, "--", f.toString] "commit")])
      | none => some (s.say "Not a git repository")
    -- a failed commit of a file IDEiL staged itself: unstage it again
    | "commit", _ =>
      let staged := s.git.stagedForCommit
      let s := s.setGit fun g => { g with stagedForCommit := none }
      let msg := if code == 0 then
        s!"Committed: {commitSummary line}" else s!"Git commit failed: {line}"
      match staged, s.git.root?, code != 0 with
      | some f, some root, true =>
        some
          ({ s.gitWant with message := msg },
            #[.io (.gitRun root #["reset", "-q", "--", f.toString] "unstage")])
      | _, _, _ => some ({ s.gitWant with message := msg }, #[])
    | "unstage", _ => some (s.gitWant, #[])  -- keep the commit's failure message
    | _, _ =>
    let msg := if code == 0 then
        (if what == "commit" then s!"Committed: {commitSummary line}" else s!"Git {what}: {line}")
      else s!"Git {what} failed: {line}"
    some ({ s.gitWant with message := msg }, #[])
  | _ => none

/-- The commit prompt's title, naming the one file that is committed. -/
def gitCommitPrompt (name : String) : String :=
  s!"Commit message for {name} (Enter commits this file only, Esc cancels)"

/-- The file "Git: Commit…" commits: the active tab's, when it is a text tab of a file that
exists. -/
def commitFile? (s : State) : Option System.FilePath :=
  if s.cur.kind != .text || !s.cur.doc.existed || s.cur.readOnly then none
  else some (s.absPath s.doc.path)

/-- `git` is on and the tree root is a repository; else the message why not. -/
def gitRoot? (s : State) : Except String System.FilePath :=
  if !s.git.enabled then .error "Git is off (IDEIL_GIT=off, or git was not found)"
  else match s.git.root? with
    | some r => .ok r
    | none => .error "Not a git repository"

/-- "Git: Commit…": ask for the message, then commit the active file only (see the comments in
the body). -/
def gitCommitCmd (s : State) : State × Array Cmd :=
  match s.gitRoot? with
  | .error e => ({ s with message := e, pickAccepted? := none }, #[])
  | .ok root =>
    match s.pickAccepted? with
    | some msg =>
      let s := { s with pickAccepted? := none }
      if msg.trimAscii.isEmpty then s.say "Commit cancelled: empty message" else
      -- only the active file, so other modified or staged files stay out
      match s.commitFile? with
      | none => s.say "Git: Commit: the active tab is not a file on disk"
      | some f =>
        let note := if s.cur.doc.dirty then " (unsaved changes are not included)" else ""
        -- a tracked file is committed as it is on disk (`commit --only -- <file>`,
        -- the index untouched, also when the commit fails); only an untracked one is added first
        -- (`git add -- <file>`, then on its answer in `gitMsg` `git commit -m <msg> -- <file>`;
        -- `stagedForCommit`: unstaged again if its commit fails)
        let untracked := s.git.marks.any fun (p, m) => m == .untracked && p == f
        if !untracked then
          (s.withMessage s!"Committing {s.cur.tabName}…{note}",
            #[.io (.gitRun root #["commit", "--only", "-m", msg, "--", f.toString] "commit")])
        else
        let s := s.setGit fun g => { g with commitAfterAdd := some (msg, f) }
        (s.withMessage s!"Committing {s.cur.tabName}…{note}",
          #[.io (.gitRun root #["add", "--", f.toString] "add")])
    | none =>
      match s.commitFile? with
      | none => s.say "Git: Commit: the active tab is not a file on disk"
      | some _ =>
        ((s.openQuickPick
          (.input (gitCommitPrompt s.cur.tabName) fun _ => some .gitCommit)).withInputRow
          "[Commit]", #[])

end State

namespace RunGit

/-- Git: Commit…, Git: Stash, Git: Refresh, and the git refresh of F5; `none` for the rest. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .gitCommit => some s.gitCommitCmd
  | .gitStash =>
    some <| match s.gitRoot? with
      | .error e => s.say e
      | .ok root => (s.withMessage "Stashing…", #[.io (.gitRun root #["stash"] "stash")])
  | .gitRefresh =>
    some <| match s.gitRoot? with
      | .error e => if s.git.enabled then (s.gitWant, #[]) else s.say e
      | .ok _ => ({ s.gitWant with message := "Git refreshed" }, #[])
  | .refreshTree => some (let (s, c) := s.refreshTree; (s.gitWant, c))  -- F5 refreshes git too
  | _ => none

end RunGit

end Ideil.UI
