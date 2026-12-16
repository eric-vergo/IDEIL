/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.UI.App
import Ideil.UI.EngineBridge
import Ideil.UI.Launch
import Ideil.Project.Workspace
import Ideil.Rt.Sysroot
import Ideil.Project.Document
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import Ideil.UI.Panel

/-!
# Regression checks: toolchain files and committing a toolchain

One section per behaviour, run from `LeanTests/Gui.lean`'s `main`.
-/

namespace ToolchainCommitRegressions

open Ideil.Core Ideil.UI
open LeanTests.Support (Check withTempDir)

/-! ## A `lean-toolchain` that names no toolchain -/

private def toolchainTests (check : Check) : IO Unit := do
  let ok (t : String) := match Ideil.Project.parseToolchain t with | .ok _ => true | _ => false
  check "toolchain: parseToolchain accepts elan's forms"
    (ok "leanprover/lean4:v4.36.0\n" && ok "v4.36.0" && ok "stable" && ok "nightly-2026-01-01" &&
     ok "leanprover/lean4-pr-releases:pr-release-1234" && ok "my-linked" && ok "4.36.0") ""
  check "parseToolchain: empty, two lines, spaces, odd bytes are malformed"
    (!ok "" && !ok "  \n" && !ok "leanprover/lean4:v4.36.0\nx" && !ok "theorem t : True" &&
     !ok "a\uFFFDb" && !ok (String.ofList (List.replicate 201 'a'))) ""
  check "parseToolchain: the trimmed name"
    (match Ideil.Project.parseToolchain "  v4.36.0 \n" with | .ok t => t == "v4.36.0" | _ => false)
    ""
  let ws (t : Option String) : Ideil.Project.Workspace :=
    { root := "/w", lakefile := "/w/lakefile.toml", name := "w", toolchain? := t }
  check "toolchainProblem?: none for no file and for IDEiL's own toolchain"
    ((← (ws none).toolchainProblem?).isNone &&
     (← (ws (some Ideil.Project.ideilToolchain)).toolchainProblem?).isNone) ""
  let p ← (ws (some "two words")).toolchainProblem?
  check "toolchainProblem?: a malformed file says why"
    ((p.getD "").startsWith "cannot resolve the toolchain of /w: lean-toolchain does not name")
    (p.getD "none")
  check "IDEiL's own toolchain name matches the one it is built with"
    (Ideil.Rt.ownToolchain == Ideil.Project.ideilToolchain) Ideil.Rt.ownToolchain
  let cached ← Ideil.Rt.sysrootCache.get
  try
    let root ← Ideil.Rt.sysroot
    withTempDir fun stale => do
      Ideil.Rt.sysrootCache.set (some stale)
      let project := ws (some Ideil.Project.ideilToolchain)
      let bin ← Ideil.Project.toolchainBin? project
      check "an empty cached root cannot supply Lean or Lake"
        (bin == some (root / "bin") && (← Ideil.Rt.sysroot) == root) s!"{bin}"
  finally
    Ideil.Rt.sysrootCache.set cached

/-! ## A special tab is never written under its pseudo-name -/

private def pseudoSaveTests (check : Check) : IO Unit := do
  let isFile := Ideil.Core.Document.isFilePath
  check "isFilePath: pseudo-names and web tabs are no files"
    (!isFile "<Welcome>" && !isFile "/r/<Color Theme>" && !isFile "web:3" && !isFile "" &&
     isFile "/r/A.lean" && isFile "a<b>.lean") ""
  withTempDir fun dir => do
    for name in ["<Welcome>", "<Color Theme>"] do
      let d : Ideil.Core.Document := { path := dir / name, displayName := name }
      let threw ← try
          discard <| d.save (Ideil.Core.Buffer.ofLines #["typed"]) .absent
          pure false
        catch _ => pure true
      check s!"Document.save refuses {name} and writes nothing"
        (threw && !(← (dir / name).pathExists)) ""

/-! ## Messages name the keys of the shell's key map -/

private def keyMessageTests (check : Check) : IO Unit := do
  let doc : EditorDoc := { buf := Buffer.ofString "def a := 1\n", doc := { path := "/p/R.lean" } }
  let tui := State.ofDoc doc 120 40
  let gui := { tui with isGui := true }
  let has (t p : String) := (t.splitOn p).length > 1
  -- the restore message (the row's example): the key map's Save and Undo for each shell
  for (st, name) in [(tui, "terminal"), (gui, "GUI")] do
    let (s1, _) := st.restoreRecovery "/p/R.lean" (some "def a := 2\n")
    let want := s!"({KeyMap.keyName st.isGui .save} saves, {KeyMap.keyName st.isGui .undo} undoes)"
    check s!"restore message names the {name}'s keys" (has s1.message want) s1.message
  check "the terminal still says Ctrl-S; the macOS app its own key"
    (KeyMap.keyName false .save == "Ctrl-S" &&
     (!System.Platform.isOSX || KeyMap.keyName true .save == "Cmd-S")) (KeyMap.keyName true .save)
  check "Restart Engine, eval warning and quit prompt follow the key map"
    (has (Ideil.UI.EngineBridge.evalWarnMessage true) (KeyMap.keyName true .restartEngine) &&
     has (Ideil.UI.EngineBridge.evalWarnMessage false) "Ctrl-R" &&
     has gui.quitPromptFor "Tab and Enter") gui.quitPromptFor
  check "the split hint and the Find in Files hint follow the key map"
    (has gui.splitHint (KeyMap.keyName true .quickOpen) &&
     KeyMap.keyNames false .findInFiles == "Alt-Shift-F or Ctrl-K Ctrl-F") (gui.splitHint)
  -- on macOS, no message of the GUI names a key with `Ctrl-` that the app binds with `Cmd-`
  if System.Platform.isOSX then
    let msgs := #[(gui.restoreRecovery "/p/R.lean" (some "x\n")).1.message, gui.quitPromptFor,
      gui.splitHint, Ideil.UI.EngineBridge.evalWarnMessage true]
    check "no Ctrl-S / Ctrl-Z / Ctrl-R / Ctrl-Q / Ctrl-P in the macOS app's messages"
      (msgs.all fun m => ["Ctrl-S", "Ctrl-Z", "Ctrl-R", "Ctrl-Q", "Ctrl-P"].all (!has m ·))
      (" | ".intercalate msgs.toList)

/-! ## The match highlight in reference and search rows -/

private def highlightTests (check : Check) : IO Unit := do
  -- a row of a search result: `rokickiDigit_le_one` at column 12 of a line indented by two spaces
  let line := "  theorem rokickiDigit_le_one (n : Nat) : rokickiDigit n ≤ 1 := by"
  let doc : EditorDoc := { buf := Buffer.ofString (line ++ "\n"), doc := { path := "/p/D.lean" } }
  let s := { State.ofDoc doc 120 40 with
    navReq? := some { id := 7, kind := .references, pos := ⟨0, 10⟩, path := "/p/D.lean" } }
  let (s1, _) := s.handleAnswer (.references 7 #[(⟨0, 10⟩, ⟨0, 29⟩)])
  match s1.panel.refs[0]? with
  | none => check "a reference row" false ""
  | some e =>
    let mt := String.ofList ((e.text.toList.drop e.pos.col).take (PxPanelList.identLen e.text
      e.pos.col))
    check "the reference row keeps the whole line: the highlight is the name"
      (mt == "rokickiDigit_le_one" && e.text == line) s!"{mt} | {e.text}"
    check "the cell row still shows the line without its indentation"
      (e.row == "D.lean:1:11 theorem rokickiDigit_le_one (n : Nat) : rokickiDigit n ≤ 1 := by")
      e.row
  -- the UI font's table holds every character of the search rows (an unmeasured `₄` was drawn
  -- narrower than measured, a gap before the hit)
  let rows := ["RokickiConstant.oddPrime", "χ₄_oddPrime", "(ZMod.χ₄ (oddPrime k)",
    "∑ i ∈ Finset.range n, α₁ ≤ ∏ j, β⁻¹", "a ∘ b ≃ c ∣ d ∈ s ⊆ t ∪ u ∩ v"]
  check "the measured characters cover subscripts, Greek and operators"
    (rows.all fun r => r.toList.all fun c => (UiMetrics.indexOf c).isSome)
    (String.ofList ((rows.foldl (· ++ ·) "").toList.filter fun c => (UiMetrics.indexOf c).isNone))
  check "the table's order is kept (ASCII, Latin-1, then the chrome's symbols)"
    (UiMetrics.indexOf 'A' == some 33 && UiMetrics.indexOf '…' == some 191) ""

/-! ## A failed git command says why -/

private def gitTests (check : Check) : IO Unit := do
  let out := "On branch scratch\nnothing to commit, working tree clean\n"
  check "the reason of a failed commit, not git's first line"
    (Git.failReason out == "nothing to commit, working tree clean") (Git.failReason out)
  check "fatal: and error: lines win; else the last line"
    (Git.failReason "x\nfatal: not a git repository\ny\n" == "fatal: not a git repository" &&
     Git.failReason "a\nb\n" == "b" && Git.failReason "" == "") ""
  let doc : EditorDoc := { buf := Buffer.ofString "x\n", doc := { path := "/r/a.lean" } }
  let s := State.ofDoc doc 120 40
  let (s1, _) := update s (.app (.gitDone "commit" 1 out))
  check "the toast names the reason"
    (s1.message == "Git commit failed: nothing to commit, working tree clean") s1.message

/-! ## IDEiL's per-process files in `$TMPDIR` -/

private def tmpFileTests (check : Check) : IO Unit := do
  let pid := Ideil.UI.Launch.processFilePid?
  check "the exact names of IDEiL's per-process files"
    (pid "ideil-gui-targets-123.txt" == some 123 && pid "ideil-gui-stderr-9.log" == some 9 &&
     pid "ideil-gui-geometry-77.txt" == some 77 && pid "ideil-stderr-5.log" == some 5) ""
  check "any other name is never touched"
    (pid "ideil-gui-targets-12x.txt" == none && pid "ideil-gui-targets-.txt" == none &&
     pid "ideil-gui-targets-12.txt.bak" == none && pid "my-ideil-gui-targets-1.txt" == none &&
     pid "ideil-home.abc" == none && pid "ideil-gui-stderr-1.txt" == none) ""
  check "a stderr log's fresh name (`-<pid>-<k>.log`) is the process's; nothing looser is"
    (pid "ideil-stderr-5-1.log" == some 5 && pid "ideil-gui-stderr-9-12.log" == some 9 &&
     pid "ideil-stderr-5-.log" == none && pid "ideil-stderr-5-1-2.log" == none &&
     pid "ideil-gui-targets-5-1.txt" == none) ""

/-- Every check of this file, in order (called by `ideil-gui-test`). -/
def run (check : Check) : IO Unit := do
  tmpFileTests check
  gitTests check
  highlightTests check
  toolchainTests check
  pseudoSaveTests check
  keyMessageTests check

end ToolchainCommitRegressions
