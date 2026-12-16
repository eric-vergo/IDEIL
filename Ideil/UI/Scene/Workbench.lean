/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build

/-!
# The workbench scene

The full window at work. It has these parts:

* the Lean text of the theme sample, with an error, a warning, four information diagnostics and a
  `sorry`;
* a selection on the current line, with the bracket pair at the caret and trailing white space;
* the added, modified and deleted marks of the gutter;
* the explorer, with a folder that holds changes and git marks (`M`, `A`, `?`, `D`, `!`), and the
  names in their git colors;
* an active, a dirty and a plain tab;
* the breadcrumbs;
* the infoview with goals (a case name, an inserted hypothesis, a removed goal) and messages;
* the problems panel;
* the status bar with engine and check labels.
-/

namespace Ideil.UI.Scene.Workbench

open Ideil.Core Ideil.Term

/-- The sample text: the theme editor's sample with trailing white space on the `answer` line. -/
def text : String :=
  "\n".intercalate ((ThemeEditor.sampleText.splitOn "\n").map fun l =>
    if l == "def answer : Nat := 42" then l ++ "   " else l)

/-- The diagnostics: the sample's error and warning, and four information diagnostics. -/
def diags : Array Diag :=
  let info (l c0 c1 : Nat) (message : String) : Diag :=
    { start := ⟨l, c0⟩, stop := ⟨l, c1⟩, severity := .info, message }
  ThemeEditor.sampleDiags ++ #[info 1 16 25 "add_zero' : n + 0 = n",
    info 5 4 9 "greet : String → String", info 8 4 10 "answer : Nat",
    info 15 0 5 "\"Hello, world!\""]

/-- The goals: a case with an inserted hypothesis, and a removed goal. -/
def goals : UIGoals := { goals := #[
  { userName? := some "succ",
    hyps := #[{ names := #["n"], type := "Nat" },
              { names := #["ih"], type := "n + 0 = n", isInserted := true }],
    type := "n + 1 + 0 = n + 1" },
  { hyps := #[{ names := #["n"], type := "Nat" }], type := "0 + 0 = 0", isRemoved := true }] }

/-- The explorer's entries under the root (`(name, isDir)`) and their git marks. -/
def entries : Array (String × Bool) :=
  #[("Sample", true), ("Basic.lean", false), ("Sample.lean", false), ("Old.lean", false),
    ("Merge.lean", false), ("notes.txt", false), ("README.md", false)]

/-- The git marks of the explorer's files. -/
def marks : Array (System.FilePath × GitMark) :=
  #[(Build.root / "Sample.lean", .modified), (Build.root / "Basic.lean", .added),
    (Build.root / "Sample" / "Util.lean", .modified), (Build.root / "notes.txt", .untracked),
    (Build.root / "Old.lean", .deleted), (Build.root / "Merge.lean", .conflict)]

/-- The workbench at `sz`. -/
def build (m : UiMetrics) (sz : Size) : State :=
  -- (the text as read from its file: the sample shows the marks of a checked file)
  let sample := (Build.doc "Sample.lean" text).readText (text ++ "\n")
  let sample := { sample with
    buf := sample.buf.setCursor ⟨1, 26⟩, anchor := some ⟨1, 16⟩, diagnostics := diags,
    gitHunks := some #[{ newStart := 9, newCount := 1, oldCount := 1 },
                       { newStart := 10, newCount := 1, oldCount := 0 },
                       { newStart := 13, newCount := 0, oldCount := 1 }] }
  let basic := Build.doc "Basic.lean" "def one : Nat := 1\n"
  let basic := { basic with doc := { basic.doc with dirty := true } }
  let readme := Build.doc "README.md" "# Sample\n"
  let s := Build.start #[basic, readme, sample] (Build.isPx sz)
  let s := { s with active := 2, prefs := { s.prefs with infoview := true } }
  let (tree, _) := s.tree.setChildren Build.root entries
  let s := { s with tree,
                    git := { s.git with enabled := true, root? := some Build.root, branch := "main",
                                        marks, dirs := #[Build.root / "Sample"], want := false } }
  let s := Build.atSize s m sz
  let s := s.applyEngineUpdate
    { path := some sample.doc.path, gen := some sample.editGen, goals := some (goals, ⟨1, 26⟩),
      engineLabel := some "engine: embedded idle",
      checkLabel := some "check: ✓", engineRun := some .ready,
      checkRun := some .accepted }
  -- (what the sample's engine would say of it: finished, re-checked)
  let g := sample.editGen
  let s := Build.said s sample.doc.path
    { engine := some (.ready, g), check := some (.accepted, g) }
  let s := s.setShowGoals true
  Build.run (Build.settle s) .problems

end Ideil.UI.Scene.Workbench
