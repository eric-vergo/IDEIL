/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.TrustPrompt

/-!
# A remembered "Stay restricted"

Run from the stub suite. The trust prompt's **Stay restricted** is remembered on disk per folder
(`Ideil.Project.Trust.rememberRestricted`), so the prompt is not shown for it again; the banner
stays; `Workspace: Manage Trust…` shows the choice and can forget it or trust the folder.

1. **The reducer**: **Stay restricted** asks the shell to remember exactly the subjects the prompt
   named; Esc remembers nothing; a check that answers a remembered subject opens no prompt by itself
   (a later session) while the banner shows; Manage Trust and the banner's **Trust…** open the
   prompt with **Forget Choice** and a line saying the choice is remembered, **Stay restricted**
   still selected; **Forget Choice** asks the shell to forget exactly those paths, and once
   forgotten the prompt opens by itself again; a failed write is said.
2. **The store on disk** (a trust file of its own and the file beside it): the record is written by
   canonical path (a link resolved); it matches only its own path, never a folder inside it nor a
   sibling with the same prefix; it is never a trust record (the folder stays restricted, the trust
   file is untouched); **Trust** forgets it; a path that is not recordable (a line break) is not
   written.
3. **A tampered file**: hand-written lines (relative paths, blanks, comments, `/` alone, control
   characters, a trailing `/`) are read by the trust file's rules; a link to the trust file itself
   is neither read nor written (a grant would otherwise erase its own record); a link is followed,
   as for every settings file; a FIFO, a file larger than the cap or one that is not text is not
   read, so nothing is remembered and the folder is asked about again, and it is kept as it is; in
   every case the folder's trust is still decided by the trust file alone.
4. **No trust file** (a mode that names none): nothing is remembered, as nothing is trusted (fail
   closed).

-/

namespace LeanTests.StayRestricted

open LeanTests.Support (Check withTempDir evs cmd hasJob keys)
open LeanTests.TrustPrompt (base answered lakeSubject pressButton)
open LeanTests.WorkspaceTrust (withMode)
open Ideil.Core Ideil.Term Ideil.UI

/-- The root's and the file's answer: `/w/proj` restricted, remembered when `kept`. -/
def answeredKept (s : State) (kept : Bool) : State × Array Cmd :=
  let t := { lakeSubject "/w/proj" with remembered := kept }
  evs s [.app (.trustChecked { path := "/w/proj", subjects := #[t] }),
    .app (.trustChecked { path := "/w/proj/A.lean", subjects := #[t] })]

/-- 1. The reducer. -/
def reducer (check : Check) : IO Unit := do
  let (s, _) := evs base [.focus false]
  let (s, _) := answered s
  let (s1, cs) := pressButton s TrustPrompt.stayLabel
  check "stay restricted: the button asks the shell to remember exactly the subjects named"
    (s1.dialog?.isNone && hasJob cs (· == .rememberRestricted #["/w/proj"]) &&
      !hasJob cs (· matches .grantTrust ..)) s!"{repr cs}"
  let (s2, _) := evs s1 [.app (.restrictedRemembered #["/w/proj"] true)]
  check "stay restricted: its answer marks the folder, says so, keeps the banner"
    ((s2.trust.subjects.all (·.remembered)) && s2.message.contains "will not ask again" &&
      s2.trust.bannerShown) s2.message
  let (s3, cs) := keys s [.esc]
  check "stay restricted: Esc closes the prompt for this session only (nothing remembered)"
    (s3.dialog?.isNone && !hasJob cs (· matches .rememberRestricted ..)) s!"{repr cs}"
  -- a later session: the check answers the folder as remembered
  let (n, _) := evs base [.focus false]
  let (n, _) := answeredKept n true
  let (n, _) := evs n [.focus false]
  check "stay restricted: a remembered folder opens no prompt by itself; the banner shows"
    (n.dialog?.isNone && n.trust.bannerShown && n.trust.toAsk.isEmpty) s!"{repr n.dialog?}"
  let (m, _) := cmd n .trustManage
  let d? := m.dialog?
  check "stay restricted: Manage Trust shows the choice, with Forget Choice; Stay restricted \
    selected"
    (match d? with
     | some d => d.title == TrustPrompt.title &&
       (d.buttons.map (·.1)) == #["Trust", TrustPrompt.forgetLabel, TrustPrompt.stayLabel] &&
       d.sel == 2 && d.body.any (·.contains "does not ask again")
     | none => false) s!"{repr d?}"
  let (f1, cs) := pressButton m TrustPrompt.forgetLabel
  check "stay restricted: Forget Choice asks the shell to forget exactly those paths"
    (f1.dialog?.isNone && hasJob cs (· == .forgetRestricted #["/w/proj"])) s!"{repr cs}"
  let (f2, _) := evs f1 [.app (.restrictedForgotten #["/w/proj"] true)]
  check "stay restricted: forgotten, the folder is no longer marked"
    (f2.trust.subjects.all (!·.remembered) && f2.message.contains "asks again") f2.message
  -- the next session after forgetting: the prompt opens by itself
  let (g, _) := evs base [.focus false]
  let (g, _) := answeredKept g false
  check "stay restricted: a folder whose choice was forgotten is asked about again"
    (g.dialog?.any (·.title == TrustPrompt.title)) ""
  let (t1, cs) := pressButton m "Trust"
  check "stay restricted: Manage Trust's Trust still trusts the remembered folder"
    (hasJob cs (· == .grantTrust #["/w/proj"]) && t1.dialog?.isNone) s!"{repr cs}"
  let (e, _) := evs s1 [.app (.restrictedRemembered #["/w/proj"] false)]
  check "stay restricted: a choice that cannot be written is said, for this session only"
    (e.message.contains "could not be remembered" && e.trust.subjects.all (!·.remembered))
    e.message

/-- 2-4. The store on disk. -/
def disk (check : Check) : IO Unit := withTempDir fun tmp => do
  let tmp ← IO.FS.realPath tmp
  let f := tmp / "home" / "trust"
  let rf : System.FilePath := f.toString ++ ".restricted"
  IO.FS.createDirAll (tmp / "home")
  IO.FS.writeFile f ""
  let proj := tmp / "proj"
  IO.FS.createDirAll (proj / "sub")
  IO.FS.writeFile (proj / "lakefile.toml") "name = \"proj\"\n"
  IO.FS.createDirAll (tmp / "projX")
  let link := tmp / "link"
  discard <| Ideil.Rt.IO.runUngated { cmd := "ln", args := #["-s", proj.toString, link.toString] }
  let m : TrustMode := .store (some f)
  let kept (p : System.FilePath) := withMode m (Ideil.Project.Trust.remembered p)
  let lvl (p : System.FilePath) := withMode m (Ideil.Project.Trust.levelOf p)
  check "stay restricted on disk: the file sits beside the trust file"
    ((← withMode m Ideil.Project.Trust.restrictedFile?) == some rf) ""
  let ok ← withMode m (Ideil.Project.Trust.rememberRestricted link)
  let text ← IO.FS.readFile rf
  check "stay restricted on disk: written by canonical path (the link resolved)"
    (ok && text == s!"{proj}\n") text.quote
  check "stay restricted on disk: the folder and its link are remembered; a folder inside it and a \
    prefix sibling are not"
    ((← kept proj) && (← kept link) && !(← kept (proj / "sub")) && !(← kept (tmp / "projX"))) ""
  check "stay restricted on disk: it is no trust record: restricted, the trust file untouched"
    ((← lvl proj) == .restricted && (← lvl (proj / "sub")) == .restricted &&
      (← IO.FS.readFile f) == "") ""
  let subs ← withMode m (Ideil.Project.Trust.subjectsOf proj false)
  check "stay restricted on disk: the check's subject says remembered"
    (subs.any fun t => t.path == proj.toString && t.remembered && t.level == .restricted)
    s!"{repr subs}"
  discard <| withMode m (Ideil.Project.Trust.grant proj)
  check "stay restricted on disk: Trust forgets the remembered choice"
    (!(← kept proj) && (← lvl proj) == .trusted && (← IO.FS.readFile rf) == "")
    (← IO.FS.readFile rf).quote
  check "stay restricted on disk: a stale prompt's Stay restricted on a trusted folder writes \
    nothing"
    ((← withMode m (Ideil.Project.Trust.rememberRestricted proj)) && !(← kept proj) &&
      (← lvl proj) == .trusted) ""
  discard <| withMode m (Ideil.Project.Trust.revoke proj)
  -- the remembered file a link to the trust file: never read or written as such
  IO.FS.writeFile f ""
  try IO.FS.removeFile rf catch _ => pure ()
  discard <| Ideil.Rt.IO.runUngated { cmd := "ln", args := #["-s", f.toString, rf.toString] }
  let g ← withMode m (Ideil.Project.Trust.grant proj)
  check "stay restricted, a link to the trust file: a grant keeps its record, nothing remembered"
    (g && (← lvl proj) == .trusted && !(← kept proj) &&
      !(← withMode m (Ideil.Project.Trust.rememberRestricted (tmp / "projX"))))
    (← IO.FS.readFile f).quote
  discard <| withMode m (Ideil.Project.Trust.revoke proj)
  try IO.FS.removeFile rf catch _ => pure ()
  IO.FS.writeFile rf ""
  let nl := tmp / "a\nb"
  IO.FS.createDirAll nl
  check "stay restricted on disk: a path with a line break is not written"
    (!(← withMode m (Ideil.Project.Trust.rememberRestricted nl)) && (← IO.FS.readFile rf) == "")
    ""
  -- 3. a tampered file
  IO.FS.writeFile rf s!"proj\n  {proj}/  \n# {tmp}/projX\n\n{tmp}/proj\x01X\n"
  check "stay restricted, tampered: hand-written lines follow the trust file's rules"
    ((← kept proj) && !(← kept (tmp / "projX")) && (← lvl proj) == .restricted) ""
  IO.FS.writeFile rf "/\n"
  check "stay restricted, tampered: `/` alone remembers `/` only, never the folders below it"
    (!(← kept proj) && (← kept "/")) ""
  let refusedCase (what : String) (make : IO Unit) : IO Unit := do
    try IO.FS.removeFile rf catch _ => pure ()
    make
    let before ← Ideil.Rt.IO.lstat rf
    let kp ← kept proj
    let wrote ← withMode m (Ideil.Project.Trust.rememberRestricted proj)
    let after ← Ideil.Rt.IO.lstat rf
    check s!"stay restricted, tampered ({what}): not read, not written through, still restricted"
      (!kp && !wrote && before.kind == after.kind && before.size == after.size &&
        (← lvl proj) == .restricted) s!"{kp} {wrote}"
  -- a link is followed, as for every settings file (the trust file's rule), and is still no trust
  let target := tmp / "elsewhere"
  IO.FS.writeFile target s!"{proj}\n"
  try IO.FS.removeFile rf catch _ => pure ()
  discard <| Ideil.Rt.IO.runUngated { cmd := "ln", args := #["-s", target.toString, rf.toString] }
  check "stay restricted, a link: read through as the trust file is; still restricted"
    ((← kept proj) && (← lvl proj) == .restricted) ""
  refusedCase "a FIFO" do
    discard <| Ideil.Rt.IO.runUngated { cmd := "mkfifo", args := #[rf.toString] }
  refusedCase "past the cap" do
    IO.FS.writeFile rf (s!"{proj}\n" ++ String.ofList (List.replicate
      (Ideil.Project.ConfigDir.smallCap + 1) '#'))
  refusedCase "not text" do
    IO.FS.writeBinFile rf (s!"{proj}\n".toUTF8 ++ ⟨#[0xff, 0xfe, 0x00]⟩)
  try IO.FS.removeFile rf catch _ => pure ()
  -- 4. no settings folder: the run's memory
  let noHome ← withMode (.store none) do
    Ideil.Project.Trust.sessionRestricted.set #[]
    let w ← Ideil.Project.Trust.rememberRestricted proj
    pure (w, ← Ideil.Project.Trust.remembered proj)
  check "stay restricted, no settings folder: fails closed outside the session-only mode"
    (!noHome.1 && !noHome.2) s!"{noHome}"

end LeanTests.StayRestricted
