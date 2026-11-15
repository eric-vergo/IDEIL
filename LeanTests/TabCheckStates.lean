/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.V3Chrome
import LeanTests.R6B5aHit

/-!
# Every engine, kernel and check state of a tab

What a Lean tab says about its file's check, over every combination of the engine's report
(`EngineRun`, `KernelRun`, `CheckRun`), the diagnostics and the declarations' kernel verdicts: the
reviewer's case (the kernel switched off, the re-check rejected, a declaration failed), the table of
all combinations of the active tab against an independent statement of the rules, the principle
that a tab never says "checked" for something the status bar would have qualified, another tab's
state, the read-only and non-Lean cases, the hover texts and marks, the status bar's colours from
one source, and the colours of the new states in every preset theme.

The contrast of a state's colour on the tab's background (`ThemePalette.controlRatio`) is checked
at 3 : 1, the ratio for marks and icons that are not body text (WCAG's non-text contrast): the error
and warning colours are VS Code's own, and some presets' do not reach the 4.5 : 1 of body text.
-/

namespace LeanTests.TabCheckStates

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- A GUI state on a `1280 × 800` point window with Lean documents `a.lean` and `b.lean` and a
Markdown file, the status bar hidden, the first tab active. -/
def base : State :=
  let s := V3Chrome.guiDocs 1280 800 #["/w/a.lean", "/w/b.lean", "/w/c.md"]
  let s := { s with prefs := { s.prefs with statusBar := false } }
  let (cols, rows) := PxFrame.gridFor s s.pxGeom.get!
  { s with cols, rows }

/-- An error diagnostic. -/
def errDiag : Diag := { start := ⟨0, 0⟩, stop := ⟨0, 3⟩, severity := .error, message := "e" }

/-- A warning diagnostic. -/
def warnDiag : Diag := { start := ⟨1, 0⟩, stop := ⟨1, 3⟩, severity := .warning, message := "w" }

/-- A declaration whose kernel verdict is `k`. -/
def declOf (k : UIKernelState) : UIDeclStatus :=
  { name := "a", kind := "definition", start := ⟨0, 0⟩, stop := ⟨0, 10⟩, sel := ⟨0, 4⟩,
    status := .ok, kernel := k }

/-- The declaration statuses of a document whose declarations have the kernel verdicts `ks`. -/
def declsOf (ks : List UIKernelState) : UIDeclStatuses :=
  { decls := (ks.map declOf).toArray, complete := true }

/-- `s` with document `i` having diagnostics `ds` and declaration statuses `d?`. -/
def withDoc (s : State) (i : Nat) (ds : Array Diag) (d? : Option UIDeclStatuses) : State :=
  { s with docs := s.docs.modify i fun d => { d with diagnostics := ds, declStatus := d? } }

/-- A check state's constructor as a word, without its text. -/
def tag : Option TabCheck → String
  | none => "none"
  | some (.kernelRejected _) => "kernelRejected"
  | some (.kernelNone _) => "kernelNone"
  | some c => s!"{repr c}"

/-- Whether `s` contains `sub`. -/
def has (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- The five engine reports. -/
def engines : List EngineRun := [.none, .restricted, .busy, .ready, .stopped]

/-- The kernel items the table runs over. -/
def kernels : List KernelRun :=
  [.unknown, .inline, .skipped, .replayRunning, .replayPassed 3, .replayRejected 2]

/-- The re-check items the table runs over. -/
def rechecks : List CheckRun :=
  [.none, .off, .pending, .running, .accepted, .declined "d", .rejected "r", .failed "timeout",
    .unavailable "external"]

/-- The diagnostic sets the table runs over: none, one warning, one error. -/
def diagSets : List (Array Diag) := [#[], #[warnDiag], #[errDiag]]

/-- The declaration cases of the table: none known, all verified, one pending, one failed. -/
def declCases : List (Option UIDeclStatuses) :=
  [none, some (declsOf [.verified, .verified]), some (declsOf [.verified, .pending]),
    some (declsOf [.verified, .failed])]

/-- An independent statement of the active tab's state from the rules: `eng`, `k`, `c`, the
diagnostics `ds` and the declaration case `d?`, as a tag (`tag`). -/
def expected (eng : EngineRun) (k : KernelRun) (c : CheckRun) (ds : Array Diag)
    (d? : Option UIDeclStatuses) : String :=
  let errs := (ds.filter (·.severity == .error)).size
  let warns := (ds.filter (·.severity == .warning)).size
  let declAny (p : UIKernelState → Bool) : Bool :=
    match d? with
    | none => false
    | some d => d.decls.any (p ·.kernel)
  let rejected := (match k with | .replayRejected _ => true | _ => false) ||
    (match c with | .rejected _ => true | _ => false) || declAny (· == .failed)
  let pending := (match k with | .replayRunning => true | _ => false) ||
    (match c with | .pending | .running => true | _ => false) || declAny (· == .pending)
  let noKernel := (match k with | .skipped => true | _ => false) ||
    (match c with | .declined _ | .failed _ => true | _ => false)
  let kernelOk := match k with | .inline | .replayPassed _ => true | _ => false
  match eng with
  | .restricted => "restricted"
  | .none => "none"
  | .stopped => "stopped"
  | .busy => "checking none"
  | .ready =>
    if errs > 0 then s!"errors {errs} {warns}"
    else if rejected then "kernelRejected"
    else if warns > 0 then s!"warnings {warns}"
    else if pending then "kernelPending"
    else if noKernel then "kernelNone"
    else if kernelOk then "passed" else "none"

/-- `s` with document `i`'s kept engine report: the engine `e`, kernel `k` and re-check `c` items
reported at its current text. -/
def withVerdict (s : State) (i : Nat) (e : EngineRun) (k : KernelRun) (c : CheckRun) : State :=
  { s with docs := s.docs.modify i fun d =>
      { d with verdict := { engine := some (e, d.editGen), kernel := some (k, d.editGen),
                            check := some (c, d.editGen) } } }

/-- The active tab's state in the table's combination, as a tag. -/
def actual (eng : EngineRun) (k : KernelRun) (c : CheckRun) (ds : Array Diag)
    (d? : Option UIDeclStatuses) : Option TabCheck :=
  let s := withDoc { base with engineRun := eng, kernelRun := k, checkRun := c } 0 ds d?
  (withVerdict s 0 eng k c).tabCheck? 0

/-- The table's tag of a state, in the notation of `expected`. -/
def tagOf : Option TabCheck → String
  | none => "none"
  | some .restricted => "restricted"
  | some .stopped => "stopped"
  | some (.checking none) => "checking none"
  | some (.checking (some l)) => s!"checking {l}"
  | some (.errors e w) => s!"errors {e} {w}"
  | some (.kernelRejected _) => "kernelRejected"
  | some (.warnings w) => s!"warnings {w}"
  | some .kernelPending => "kernelPending"
  | some (.kernelNone _) => "kernelNone"
  | some .passed => "passed"
  | some (.readOnly o) => s!"readOnly {o}"
  | some .outdated => "outdated"

/-- Every combination of the table: engine, kernel, re-check, diagnostics, declarations, with the
state computed and the expected tag. -/
def table : List (EngineRun × KernelRun × CheckRun × Array Diag × Option UIDeclStatuses ×
    Option TabCheck × String) :=
  engines.flatMap fun e => kernels.flatMap fun k => rechecks.flatMap fun c =>
    diagSets.flatMap fun ds => declCases.map fun d =>
      (e, k, c, ds, d, actual e k c ds d, expected e k c ds d)

/-- The kernel verdicts of the declarations `d`. -/
def declKernels (d : UIDeclStatuses) : Array UIKernelState := d.decls.map (·.kernel)

/-- The reviewer's case, the tab check of the active tab, the table, the principle. -/
def active (check : Check) : IO Unit := do
  -- the reviewer's case
  let s0 : State :=
    { base with
      engineLabel := "supervised ✓", engineRun := .ready, kernelRun := .skipped,
      checkRun := .rejected "x", kernelLabel := "kernel: NONE", checkLabel := "check: rejected: x" }
  let s := withVerdict (withDoc s0 0 #[] (some (declsOf [.failed]))) 0 .ready .skipped
    (.rejected "x")
  let r := s.tabCheck? 0
  check "tab states: kernel off, re-check rejected and a failed declaration is rejected"
    ((match r with | some (.kernelRejected _) => true | _ => false) && r != some .passed)
    s!"{repr r}"
  -- the table
  let bad := table.filter fun (_, _, _, _, _, a, x) => tagOf a != x
  let shown := (bad.take 3).map fun (e, k, c, ds, d, a, x) =>
    s!"{repr e} {repr k} {repr c} diags={ds.size} decls={repr (d.map declKernels)} " ++
      s!"got {repr a} expected {x}"
  check "tab states: every combination of the active tab"
    (bad.isEmpty && table.length == 3240) s!"{table.length} cases, {bad.length} differ: {shown}"
  -- the principle
  let noKernelVerdict (k : KernelRun) : Bool :=
    match k with | .inline | .replayPassed _ => true | _ => false
  let badPassed := table.filter fun (_, k, c, ds, d, a, _) =>
    a == some .passed &&
      !(noKernelVerdict k &&
        (match c with
          | .rejected _ | .declined _ | .failed _ | .pending | .running => false
          | _ => true) &&
        (match d with
          | none => true
          | some d => !d.decls.any fun x => x.kernel == .failed || x.kernel == .pending) &&
        ds.isEmpty)
  check "tab states: passed is never shown for something the status bar would qualify"
    (badPassed.isEmpty && table.any (fun (_, _, _, _, _, a, _) => a == some .passed))
    s!"{badPassed.length} violations"

/-- Another tab's state from what it kept, the read-only and non-Lean cases. -/
def others (check : Check) : IO Unit := do
  let s1 : State := { base with engineRun := .ready, kernelRun := .inline, checkRun := .none }
  let s0 := withVerdict s1 1 .ready .inline .none
  let other (st : State) (ds : Array Diag) (d? : Option UIDeclStatuses) : Option TabCheck :=
    (withDoc st 1 ds d?).tabCheck? 1
  let failed := other s0 #[] (some (declsOf [.verified, .failed]))
  check "tab states: another tab with a failed declaration is rejected by the kernel"
    (tag failed == "kernelRejected") s!"{repr failed}"
  let pend := other s0 #[] (some (declsOf [.pending]))
  check "tab states: another tab with a pending declaration waits for the kernel"
    (pend == some .kernelPending) s!"{repr pend}"
  let ok := other s0 #[] (some (declsOf [.verified]))
  check "tab states: another tab with every declaration verified passed" (ok == some .passed)
    s!"{repr ok}"
  let off := other (withVerdict s0 1 .ready .skipped .none) #[] (some (declsOf [.verified]))
  check "tab states: another tab with the kernel check switched off is not kernel-checked"
    (tag off == "kernelNone") s!"{repr off}"
  let line := { s0 with docs := s0.docs.modify 1 fun d => { d with progressLine := some 4 } }
  check "tab states: another tab with a progress line is checking"
    (line.tabCheck? 1 == some (.checking (some 5))) s!"{repr (line.tabCheck? 1)}"
  let errs := other s0 #[errDiag, warnDiag] (some (declsOf [.failed]))
  check "tab states: another tab with errors says errors before the kernel"
    (errs == some (.errors 1 1)) s!"{repr errs}"
  -- read-only and non-Lean
  let ro := { s0 with docs := s0.docs.modify 1 fun d => { d with readOnly := true } }
  check "tab states: a read-only file is read-only" (ro.tabCheck? 1 == some (.readOnly false))
    s!"{repr (ro.tabCheck? 1)}"
  check "tab states: a Markdown file has no check state" (s0.tabCheck? 2 == none)
    s!"{repr (s0.tabCheck? 2)}"

/-- Every state with its name, one of each constructor. -/
def allStates : List TabCheck :=
  [.readOnly false, .restricted, .stopped, .checking none, .outdated, .errors 1 0,
    .kernelRejected "x", .warnings 1, .kernelPending, .kernelNone "y", .passed]

/-- Whether the list `l` has no repeated element. -/
def distinct (l : List String) : Bool :=
  l.all fun x => (l.filter (· == x)).length == 1

/-- The hover texts and marks of the states. -/
def texts (check : Check) : IO Unit := do
  let news : List TabCheck := [.kernelRejected "x", .kernelPending, .kernelNone "y", .passed]
  let ds := news.map TabCheck.describe
  check "tab states: the hover text of each new state is its own and mentions the kernel"
    (distinct ds && ds.all (has · "kernel")) s!"{ds}"
  let ms := allStates.map TabCheck.mark
  check "tab states: the marks are distinct across all states" (distinct ms) s!"{ms}"

/-- The status bar's colours and the active tab's from one source. -/
def barColours (check : Check) : IO Unit := do
  let s := { base with engineRun := .ready, engineLabel := "supervised ✓" }
  let k1 := { s with kernelRun := .replayRejected 2 }
  let k2 := { s with kernelRun := .replayPassed 3 }
  let kt := "kernel: lean4lean ✗ 2"
  check "tab states: the kernel item is red when the replay rejected, whatever its text says"
    (statusItemSlot? k1 kt == some .statusItemError && statusItemSlot? k2 kt == none)
    s!"{repr (statusItemSlot? k1 kt)} {repr (statusItemSlot? k2 kt)}"
  let c1 := { s with checkRun := .rejected "x" }
  let c2 := { s with checkRun := .declined "d" }
  let e := { s with engineRun := .restricted, engineLabel := "engine: - (restricted)" }
  check "tab states: the check item is red when rejected and yellow when declined"
    (statusItemSlot? c1 "check: rejected: x" == some .statusItemError &&
      statusItemSlot? c2 "check: declined: d" == some .statusItemWarning)
    s!"{repr (statusItemSlot? c1 "check: rejected: x")} \
      {repr (statusItemSlot? c2 "check: declined: d")}"
  check "tab states: the engine item of a restricted folder is prominent"
    (statusItemSlot? e "engine: - (restricted)" == some .statusItemProminent)
    s!"{repr (statusItemSlot? e "engine: - (restricted)")}"

/-- The presets of the View menu's colour themes. -/
def presets : List (String × ThemeSpec) :=
  [("Dark 2026", .dark2026), ("Dark Modern", .darkModern), ("Dark+", .darkPlusGui),
   ("Dark 16", .dark16), ("Light+", .light), ("Light 2026", .light2026),
   ("IDEiL Dark", .ideilDark), ("IDEiL Light", .ideilLight)]

/-- The colours of the new states in every preset theme: defined, and the error and warning
colours read on the tab's background. -/
def colours (check : Check) : IO Unit := do
  let mut undefined : Array String := #[]
  let mut weak : Array String := #[]
  for (nm, sp) in presets do
    let s := base.setTheme sp
    for c in [TabCheck.kernelRejected "x", .kernelNone "y", .kernelPending, .outdated] do
      if (PxTabs.checkColor? s c).isNone then undefined := undefined.push s!"{nm} {c.mark}"
    let bg := s.theme.editor.bg
    for (what, col) in [("error", (s.theme.diag .error).fg),
        ("warning", (s.theme.diag .warning).fg)] do
      let r := ThemePalette.controlRatio s.theme bg col
      if r < 3 then weak := weak.push s!"{nm} {what} {r}"
  check "tab states: the new states have a colour in every preset theme" undefined.isEmpty
    s!"{undefined}"
  check "tab states: the error and warning colours read on the tab's background (3 : 1)"
    weak.isEmpty s!"{weak}"

/-- All checks of the unit. -/
def run (check : Check) : IO Unit := do
  active check
  others check
  texts check
  barColours check
  colours check

end LeanTests.TabCheckStates
