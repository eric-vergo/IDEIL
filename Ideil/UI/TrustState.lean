/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Workspace trust: the levels, the subjects of a check and the reducer's view of them

The types the trust prompt and banner share with the shell's answers (`AppMsg.trustChecked`), at
the bottom of the UI core so that `AppMsg`, `State` and the pure policy (`Ideil.UI.TrustPolicy`)
can all name them.

**The level** (`Trust`): `trusted` (a record in the trust store covers the subject), `restricted`
(trust is on and no record covers it), `unchecked` (trust is switched off).

**The subjects** (`TrustSubject`). A check names the directories whose code would run, which are
not always the folder that was opened: the Lake workspace's root (its lakefile runs at
`lake setup-file` and `lake build`), the repository's top (git reads its configuration), or, for a
Lean file outside any Lake workspace, the file itself. The prompt names these, and **Trust**
records exactly these (`Ideil.Project.Trust.subjectsOf`, `grant`).

**The view** (`TrustView`): whether trust is on in this process, the subjects of the workspace root
and of the active Lean file as last checked, the subjects already put to the user in this session
(they are not asked again in it; Esc closes the prompt for this session only, while **Stay
restricted** is remembered on disk per folder, `TrustSubject.remembered`, and the prompt is not
shown for that folder again) and the subjects whose banner the user closed. The banner shows while a
subject of the root or the active file is restricted and its banner is not closed
(`TrustView.bannerShown`).

## References

* `docs/research/round7/SECURITY.md` S-1; `docs/decisions/WP7-TR6-workspace-trust.md`,
  `docs/decisions/WP7-TR7-trust-prompt.md`.
-/

namespace Ideil.UI

/-- The trust of the folder (or loose file) a command acts on. -/
inductive Trust where
  /-- The user trusted it: a record in the trust store covers it. -/
  | trusted
  /-- Trust is on and no record covers it: nothing of the folder's runs. -/
  | restricted
  /-- Trust is switched off: everything runs, as before trust existed. -/
  | unchecked
deriving Repr, BEq, DecidableEq, Inhabited

/-- Why a directory (or file) is a subject of a trust check. -/
inductive TrustSubjectKind where
  /-- A Lake workspace's root: Lake elaborates its lakefile, the engine runs its code. -/
  | lakeRoot
  /-- A git repository's top: git reads its configuration. -/
  | gitTop
  /-- A Lean file outside any Lake workspace: the engine runs its code. -/
  | file
deriving Repr, BEq, DecidableEq, Inhabited

namespace TrustSubjectKind

/-- How the prompt describes a subject of this kind. -/
def noun : TrustSubjectKind → String
  | .lakeRoot => "Lake project"
  | .gitTop => "Git repository"
  | .file => "Lean file"

end TrustSubjectKind

/-- One subject of a trust check: its canonical path, why it is one, and its level. -/
structure TrustSubject where
  /-- The canonical real path (no trailing `/`). -/
  path : String
  /-- Why it is a subject. -/
  kind : TrustSubjectKind
  /-- Its trust level when it was checked. -/
  level : Trust
  /-- The trust records that cover it when it is trusted (its own path, or a folder above it), as
  `Workspace: Manage Trust…` lists them and **Stop Trusting** removes them. -/
  records : Array String := #[]
  /-- The user chose **Stay restricted** for exactly this path and it was remembered
  (`Ideil.Project.Trust.remembered`; only for a restricted subject): the prompt is not shown for it
  by itself, the banner still is, and `Workspace: Manage Trust…` can forget the choice. -/
  remembered : Bool := false
deriving Repr, BEq, Inhabited

namespace TrustSubject

/-- The last component of the subject's path, for the banner (`/` itself for the root). -/
def name (t : TrustSubject) : String :=
  match (t.path.splitOn "/").getLast? with
  | some n => if n.isEmpty then t.path else n
  | none => t.path

end TrustSubject

/-- The answer of a trust check (`AppJob.checkTrust`): the path asked about and its subjects. -/
structure TrustInfo where
  /-- The path that was checked: a workspace root or a file, as asked. -/
  path : String
  /-- The subjects whose code would run for it, at most one per path (none: nothing of the
  folder's runs, as in a folder that is neither a Lake workspace nor in a repository). -/
  subjects : Array TrustSubject := #[]
deriving Repr, BEq, Inhabited

namespace TrustInfo

/-- The subjects in restricted mode. -/
def restricted (i : TrustInfo) : Array TrustSubject := i.subjects.filter (·.level == .restricted)

/-- The level of the subject of kind `k` (`none`: no subject of that kind). -/
def levelOf? (i : TrustInfo) (k : TrustSubjectKind) : Option Trust :=
  (i.subjects.find? (·.kind == k)).map (·.level)

end TrustInfo

/-- The reducer's view of workspace trust (see the module docstring). -/
structure TrustView where
  /-- Trust is on in this process (`Ideil.Project.Trust.mode` is not `off`, which only the test
  build's `IDEIL_TRUST=off` makes it); off, nothing is checked. -/
  enabled : Bool := false
  /-- The workspace root the last root check was sent for (`""`: none). -/
  rootAsked : String := ""
  /-- The active Lean file the last file check was sent for (`""`: none). -/
  docAsked : String := ""
  /-- The workspace root's answer (`none`: not answered yet, or no root). -/
  root? : Option TrustInfo := none
  /-- The active Lean file's answer (`none`: not answered yet, or no Lean file is active). -/
  doc? : Option TrustInfo := none
  /-- Subjects already put to the user in this session: not asked again until the next one. -/
  asked : Array String := #[]
  /-- Subjects whose banner the user closed (for this session). -/
  hidden : Array String := #[]
  /-- The subjects the open prompt names: what its **Trust** records. -/
  prompting : Array TrustSubject := #[]
deriving Repr, BEq, Inhabited

namespace TrustView

/-- `ts` with one subject per path, the first of each kept (the root and the active file often
name the same Lake project or repository). -/
def onePerPath (ts : Array TrustSubject) : Array TrustSubject :=
  ts.foldl (init := #[]) fun acc t => if acc.any (·.path == t.path) then acc else acc.push t

/-- The subjects of the root and the active file in restricted mode, one per path. -/
def restricted (v : TrustView) : Array TrustSubject :=
  onePerPath ((v.root?.map (·.restricted)).getD #[] ++ (v.doc?.map (·.restricted)).getD #[])

/-- Every subject of the root and the active file, trusted or not, one per path (the root's
first): what `Workspace: Manage Trust…` lists. -/
def subjects (v : TrustView) : Array TrustSubject :=
  onePerPath ((v.root?.map (·.subjects)).getD #[] ++ (v.doc?.map (·.subjects)).getD #[])

/-- The restricted subjects not yet put to the user, in this session or by a remembered **Stay
restricted**: the prompt's. -/
def toAsk (v : TrustView) : Array TrustSubject :=
  if !v.enabled then #[] else v.restricted.filter fun t => !v.asked.contains t.path && !t.remembered

/-- The restricted subjects whose banner is not closed. -/
def bannerSubjects (v : TrustView) : Array TrustSubject :=
  if !v.enabled then #[] else v.restricted.filter (!v.hidden.contains ·.path)

/-- The banner is shown. -/
def bannerShown (v : TrustView) : Bool := !v.bannerSubjects.isEmpty

/-- The level of the workspace's Lake project (`none`: no root answer yet, or the root is in no
Lake workspace); the blueprint site's trust. -/
def lakeLevel? (v : TrustView) : Option Trust := v.root?.bind (·.levelOf? .lakeRoot)

end TrustView

end Ideil.UI
