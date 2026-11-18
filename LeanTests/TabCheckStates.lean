/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import LeanTests.PixelHitPath
import LeanTests.Support.Said

/-!
# Every engine, kernel and check state of a tab

What a Lean tab says about its file's check, over every combination of the engine's report
(`EngineRun`, `KernelRun`, `CheckRun`), the diagnostics and the declarations' kernel verdicts: the
case of the kernel switched off, the re-check rejected and a declaration failed, the table of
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
  let s := PixelChrome.guiDocs 1280 800 #["/w/a.lean", "/w/b.lean", "/w/c.md"]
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
  { s with docs := s.docs.modify i fun d =>
      { d with diagnostics := ds, declStatus := d?, declFresh := some d.buf.lines.size } }

/-- A check state's constructor as a word, without its text. -/
def tag : Option TabCheck → String
  | none => "none"
  | some (.kernelRejected _) => "kernelRejected"
  | some (.kernelNone _) => "kernelNone"
  | some (.elaborated _) => "elaborated"
  | some (.passed _) => "passed"
  | some (.unconfirmed _) => "unconfirmed"
  | some (.noProject _) => "noProject"
  | some (.replayed ..) => "replayed"
  | some c => s!"{repr c}"

/-- Whether `s` contains `sub`. -/
def has (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- The seven engine reports. -/
def engines : List EngineRun :=
  [.none, .restricted, .busy, .ready, .stopped, .unconfirmed "u", .unread, .noProject "p", .seen]

/-- Whether `s` is the positive state of an independent acceptance. -/
def isPassed : Option TabCheck → Bool
  | some (.passed _) => true
  | _ => false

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
  -- the inline kernel switched off counts only while the re-check has not accepted the text
  let noKernel := ((match k with | .skipped => true | _ => false) &&
      !(match c with | .accepted => true | _ => false)) ||
    (match c with | .declined _ | .failed _ => true | _ => false)
  let kernelOk := match k with | .inline | .replayPassed _ => true | _ => false
  -- an independent acceptance of this generation (the text is saved): the re-check's alone.
  -- lean4lean's replay covers the file's own declarations and is its own state
  let accepted := match c with | .accepted => true | _ => false
  let replayed := match k with | .replayPassed _ => true | _ => false
  match eng with
  | .unconfirmed _ => "unconfirmed"
  | .unread => "outdated"
  -- finished without the project's settings: its errors, else no verdict, whatever a second
  -- checker said
  | .noProject _ => if errs > 0 then s!"errors {errs} {warns}" else "noProject"
  | .restricted => "restricted"
  | .none => "none"
  | .stopped => "stopped"
  | .busy => "checking none"
  -- finished when its tab was last the followed one: its problems, else one neutral state,
  -- whatever a second checker said
  | .seen =>
    if errs > 0 then s!"errors {errs} {warns}"
    else if rejected then "kernelRejected"
    else if warns > 0 then s!"warnings {warns}" else "seen"
  | .ready =>
    if errs > 0 then s!"errors {errs} {warns}"
    else if rejected then "kernelRejected"
    else if warns > 0 then s!"warnings {warns}"
    else if pending then "kernelPending"
    else if noKernel then "kernelNone"
    else if accepted then "passed"
    else if replayed then "replayed"
    else if kernelOk then "elaborated" else "none"

/-- `s` with what an engine says of document `i`: the engine `e`, kernel `k` and re-check `c`
items, said of its current text. -/
def withVerdict (s : State) (i : Nat) (e : EngineRun) (k : KernelRun) (c : CheckRun) : State :=
  LeanTests.Support.saidAt s i fun d _ =>
    { engine := some (e, d.editGen), kernel := some (k, d.editGen), check := some (c, d.editGen) }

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
  | some (.passed _) => "passed"
  | some (.elaborated _) => "elaborated"
  | some (.unconfirmed _) => "unconfirmed"
  | some (.noProject _) => "noProject"
  | some (.replayed ..) => "replayed"
  | some (.readOnly o) => s!"readOnly {o}"
  | some .outdated => "outdated"
  | some .seen => "seen"

/-- Every combination of the table: engine, kernel, re-check, diagnostics, declarations, with the
state computed and the expected tag. -/
def table : List (EngineRun × KernelRun × CheckRun × Array Diag × Option UIDeclStatuses ×
    Option TabCheck × String) :=
  engines.flatMap fun e => kernels.flatMap fun k => rechecks.flatMap fun c =>
    diagSets.flatMap fun ds => declCases.map fun d =>
      (e, k, c, ds, d, actual e k c ds d, expected e k c ds d)

/-- The kernel verdicts of the declarations `d`. -/
def declKernels (d : UIDeclStatuses) : Array UIKernelState := d.decls.map (·.kernel)

/-- The kernel-off case, the tab check of the active tab, the table, the principle. -/
def active (check : Check) : IO Unit := do
  -- the kernel switched off, the re-check rejected, a declaration failed
  let s0 : State :=
    { base with
      engineLabel := "supervised idle", engineRun := .ready, kernelRun := .skipped,
      checkRun := .rejected "x", kernelLabel := "kernel: NONE", checkLabel := "check: rejected: x" }
  let s := withVerdict (withDoc s0 0 #[] (some (declsOf [.failed]))) 0 .ready .skipped
    (.rejected "x")
  let r := s.tabCheck? 0
  check "tab states: kernel off, re-check rejected and a failed declaration is rejected"
    ((match r with | some (.kernelRejected _) => true | _ => false) && !isPassed r)
    s!"{repr r}"
  -- the inline kernel switched off: the mark follows what was checked. A saved text the
  -- re-check accepted is passed, and its words name what was skipped; without that acceptance
  -- the tab says that no kernel checked the text and why
  let off (c : CheckRun) := (withVerdict base 0 .ready .skipped c).tabCheck? 0
  let offDescribe (c : CheckRun) := ((off c).map TabCheck.describe).getD ""
  check "tab states: kernel off and the re-check accepted is passed, and says what was skipped"
    (isPassed (off .accepted) &&
      offDescribe .accepted == "No errors or warnings; this saved version was re-checked by a \
        second checker (the verified re-check of the saved file), which accepted it; Lean's own \
        kernel was switched off while it was elaborated (kernel: NONE)") (offDescribe .accepted)
  check "tab states: kernel off without an accepted re-check is not checked by any kernel"
    ((match off .none, off .off with
        | some (.kernelNone _), some (.kernelNone _) => true | _, _ => false) &&
      has (offDescribe .off) "Lean's own kernel is switched off (kernel: NONE), and no second \
        checker has checked this text: the re-check is switched off" &&
      has (offDescribe .none) "not checked by any kernel")
    s!"{offDescribe .none} | {offDescribe .off}"
  -- the table
  let bad := table.filter fun (_, _, _, _, _, a, x) => tagOf a != x
  let shown := (bad.take 3).map fun (e, k, c, ds, d, a, x) =>
    s!"{repr e} {repr k} {repr c} diags={ds.size} decls={repr (d.map declKernels)} " ++
      s!"got {repr a} expected {x}"
  check "tab states: every combination of the active tab"
    (bad.isEmpty && table.length == 5832) s!"{table.length} cases, {bad.length} differ: {shown}"
  -- the principle
  let independent (k : KernelRun) (c : CheckRun) : Bool :=
    (match k with | .replayPassed _ => true | _ => false) ||
      (match c with | .accepted => true | _ => false)
  let badPassed := table.filter fun (_, k, c, ds, d, a, _) =>
    isPassed a &&
      !(independent k c &&
        (match c with
          | .rejected _ | .declined _ | .failed _ | .pending | .running => false
          | _ => true) &&
        (match d with
          | none => true
          | some d => !d.decls.any fun x => x.kernel == .failed || x.kernel == .pending) &&
        ds.isEmpty)
  check "tab states: passed is never shown for something the status bar would qualify"
    (badPassed.isEmpty && table.any (fun (_, _, _, _, _, a, _) => isPassed a))
    s!"{badPassed.length} violations"
  -- the weaker positive state: Lean's own kernel inline and nothing independent
  let weakOnly := table.filter fun (_, k, c, _, _, a, _) =>
    (match a with | some (.elaborated _) => true | _ => false) &&
      (independent k c || (match k with | .inline => false | _ => true))
  check "tab states: elaborated is only Lean's inline kernel without an independent acceptance"
    (weakOnly.isEmpty && table.any (fun (_, _, _, _, _, a, _) =>
      match a with | some (.elaborated _) => true | _ => false))
    s!"{weakOnly.length} violations"
  -- an unsaved buffer has no acceptance, whatever was accepted of its text before
  let dirtyDoc := fun (st : State) =>
    { st with docs := st.docs.modify 0 fun d => { d with doc := { d.doc with dirty := true } } }
  let acc := (dirtyDoc (withVerdict base 0 .ready .inline .accepted)).tabCheck? 0
  let rep := (dirtyDoc (withVerdict base 0 .ready (.replayPassed 3) .none)).tabCheck? 0
  check "tab states: an unsaved buffer is elaborated, never passed, though it was accepted; a \
      replay of it is the replay's own state"
    (tag acc == "elaborated" && tag rep == "replayed") s!"{repr acc} {repr rep}"
  let clean := (withVerdict base 0 .ready .inline .accepted).tabCheck? 0
  check "tab states: a saved text accepted at this generation is passed, inline alone is elaborated"
    (isPassed clean && tag ((withVerdict base 0 .ready .inline .none).tabCheck? 0) == "elaborated")
    s!"{repr clean}"
  -- an acceptance of another generation is no acceptance
  let stale := LeanTests.Support.saidAt base 0 fun d _ =>
    { engine := some (.ready, d.editGen), kernel := some (.inline, d.editGen),
      check := some (.accepted, d.editGen + 1) }
  check "tab states: a re-check accepted at another generation is not an acceptance of this one"
    (tag (stale.tabCheck? 0) != "passed") s!"{repr (stale.tabCheck? 0)}"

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
  -- a tab that is not the followed one has no positive mark, and none that waits for one: where
  -- it has no problem it says only that it was checked when last in front
  check "tab states: another tab with a pending declaration says it was checked when last in \
      front, not that a kernel's verdict is to come"
    (pend == some .seen) s!"{repr pend}"
  let ok := other s0 #[] (some (declsOf [.verified]))
  check "tab states: another tab with every declaration verified by Lean's kernel shows no dash: \
      it was checked when last in front"
    (ok == some .seen) s!"{repr ok}"
  let acc1 := other (withVerdict s0 1 .ready .inline .accepted) #[] (some (declsOf [.verified]))
  check "tab states: another tab whose text the re-check accepted shows no tick: it was checked \
      when last in front, in the dim colour, with a hover that says it is not confirmed"
    (acc1 == some .seen && TabCheck.mark .seen == "·" && (TabCheck.style? base.theme .seen).isNone &&
      has (TabCheck.describe .seen) "not confirmed")
    s!"{repr acc1}"
  let off := other (withVerdict s0 1 .ready .skipped .none) #[] (some (declsOf [.verified]))
  check "tab states: another tab with the kernel check switched off says it was checked when last \
      in front"
    (off == some .seen) s!"{repr off}"
  -- the tab shown in the other editor group is not the followed one either
  let split := { s0 with docs := s0.docs.extract 0 1, active := 0,
                         other? := some { docs := s0.docs.extract 1 2, active := 0 } }
  let split := withVerdict (withVerdict split 0 .ready .inline .accepted) 0 .ready .inline .accepted
  check "tab states: the followed tab reads its engine's finished check, and the same row read \
      for the other editor group's shown tab (drawn as its own) is not positive"
    (split.follows split.cur && (split.verdictOf split.cur).engine.any (·.1 == .ready) &&
      !(split.inactiveLook.follows split.inactiveLook.cur) &&
      (List.range split.inactiveLook.docs.size).all fun i =>
        !(split.inactiveLook.tabCheck? i matches some (.passed _) | some (.elaborated _)
          | some (.replayed ..)))
    s!"{repr (split.tabCheck? 0)} {repr (split.inactiveLook.tabCheck? 0)}"
  let line := { s0 with docs := s0.docs.modify 1 fun d => { d with progressLine := some 4 } }
  check "tab states: another tab with a progress line is checking, without a line (the line is \
      the shown document's)"
    (line.tabCheck? 1 == some (.checking none)) s!"{repr (line.tabCheck? 1)}"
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
    .kernelRejected "x", .warnings 1, .kernelPending, .kernelNone "y", .elaborated "w", .passed "r"]

/-- Whether the list `l` has no repeated element. -/
def distinct (l : List String) : Bool :=
  l.all fun x => (l.filter (· == x)).length == 1

/-- The hover texts and marks of the states. -/
def texts (check : Check) : IO Unit := do
  let news : List TabCheck := [.kernelRejected "x", .kernelPending, .kernelNone "y", .passed "r"]
  let ds := news.map TabCheck.describe
  check "tab states: the hover text of each new state is its own; the kernel's states name it"
    (distinct ds && has ds[0]! "kernel" && has ds[1]! "second check" && has ds[2]! "kernel" &&
      -- the state without a second checker claims no kernel verdict, in none of these words
      (["kernel", "accepted", "verified", "proved"].all fun w =>
        !has (TabCheck.elaborated "it has unsaved changes").describe w) &&
      (TabCheck.elaborated "w").describe == "Lean's elaborator reported no errors or warnings \
        for this text; not checked by a second checker: w") s!"{ds}"
  check "tab states: the hover text of passed names the independent check of this saved version"
    (has (TabCheck.passed "a second checker (the verified re-check of the saved file), which \
        accepted it").describe
      "re-checked by a second checker (the verified re-check of the saved file)") ""
  -- lean4lean's replay: its own state, never the tick, and its words say what was not replayed
  let rp : TabCheck := .replayed 3 "the re-check is switched off"
  let rpTab := (withVerdict base 0 .ready (.replayPassed 3) .off).tabCheck? 0
  check "tab states: a passed lean4lean replay without the re-check is marked K+, not the double \
      tick, in no success colour, and says that imported constants are taken as given"
    (tag rpTab == "replayed" && !isPassed rpTab && rp.mark == "K+" && !has rp.mark "✓" &&
      !(allStates.map TabCheck.mark).contains rp.mark && (TabCheck.style? base.theme rp).isNone &&
      PxTabs.checkColor? base rp == some base.theme.dim.fg &&
      PxTabs.checkIcon? rp != PxTabs.checkIcon? (.passed "r") &&
      has rp.describe "lean4lean replayed this file's own declarations" &&
      has rp.describe "Constants taken from imported modules were not replayed" &&
      !has rp.describe "second checker") rp.describe
  check "tab states: with the re-check's acceptance of the saved text the tab is passed, replay \
      or not" (isPassed ((withVerdict base 0 .ready (.replayPassed 3) .accepted).tabCheck? 0)) ""
  -- the gutter and the status bar say the same of a replay
  let rd : UIDeclStatus := { declOf .replayed with status := .accomplished }
  check "tab states: a replayed declaration's gutter mark is a ring, not a tick; the re-check's \
      acceptance is the tick"
    (Chrome.declGlyph rd == some ("○", .replayed) &&
      Chrome.declGlyph { rd with kernel := .verified } == some ("✓✓", .proved) &&
      (Chrome.markStyle base.theme .replayed) == base.theme.dim &&
      kernelStateOf { okLines := #[0] } 0 0 #["a"] == .replayed &&
      kernelStateOf { okLines := #[0], accepted := true } 0 0 #["a"] == .verified)
    s!"{repr (Chrome.declGlyph rd)}"
  check "tab states: the status bar words a passed replay without a tick"
    (replayWords "kernel: lean4lean ✓ 12" == "kernel: lean4lean replayed 12 (imports as given)" &&
      replayWords "kernel: cpp" == "kernel: cpp" &&
      replayWords "kernel: lean4lean ✗ 2" == "kernel: lean4lean ✗ 2") ""
  let ms := allStates.map TabCheck.mark
  check "tab states: the marks are distinct across all states" (distinct ms) s!"{ms}"
  -- a check no longer confirmed and a text changed since its check have marks of their own
  let u : TabCheck := .unconfirmed "u"
  check "tab states: an unconfirmed check is marked ? with a hover text of its own"
    (u.mark == "?" && TabCheck.outdated.mark == "Δ" &&
      PxTabs.checkIcon? u != PxTabs.checkIcon? .outdated &&
      -- the only tick is the accepted state's; the state without a second checker is a dash
      (TabCheck.passed "r").mark == "✓✓" && (TabCheck.elaborated "w").mark == "–" &&
      (allStates.filter fun st => has st.mark "✓") == [TabCheck.passed "r"] &&
      PxTabs.checkIcon? (.elaborated "w") == some (Codicon.cp "dash") &&
      !(allStates.map TabCheck.describe).contains u.describe) s!"{u.describe}"
  -- finished without the project's settings: a state of its own, and nothing positive
  let np : TabCheck := .noProject "Lake's lookup of this file was stopped"
  check "tab states: a file checked without the project's settings is marked L? in no success \
      colour, and its hover says so and how to ask Lake again"
    (np.mark == "L?" && !(allStates.map TabCheck.mark).contains np.mark &&
      !np.isProblem && !np.isError && (TabCheck.style? base.theme np).isNone &&
      PxTabs.checkColor? base np == some base.theme.dim.fg &&
      np.describe == "Not checked with the project's settings: Lake's lookup of this file was \
        stopped (Lean: Restart Engine asks Lake again)") np.describe
  let npTab (k : KernelRun) (c : CheckRun) (ds : Array Diag) :=
    (withVerdict (withDoc base 0 ds (some (declsOf [.verified, .verified]))) 0 (.noProject "p") k
      c).tabCheck? 0
  check "tab states: without the project's settings no acceptance of a second checker gives a \
      tick or a dash; errors found are still shown as errors"
    (tag (npTab (.replayPassed 3) .accepted #[]) == "noProject" &&
      tag (npTab .inline .accepted #[warnDiag]) == "noProject" &&
      npTab .inline .accepted #[errDiag] == some (.errors 1 0)) ""
  -- the gutter: a declaration a second checker accepted shows no tick there either
  let src := "theorem a1 : 1 = 1 := rfl\n\ntheorem a2 : 2 = 2 := sorry"
  let b := Buffer.ofString src
  let dd (n : String) (l : Nat) (st : UIDeclState) : UIDeclStatus :=
    { name := n, kind := "theorem", start := ⟨l, 0⟩, stop := ⟨l, 5⟩, sel := ⟨l, 8⟩, status := st,
      constants := #[n] }
  let dsts : UIDeclStatuses :=
    { decls := #[dd "a1" 0 .accomplished, dd "a2" 2 .sorry],
      text := (List.range b.lineCount).toArray.map b.getLine, version := 1,
      coveredThroughLine := 3, complete := true }
  let dsts := dsts.mergeKernel { accepted := true }
  let g0 : State := { State.ofDoc { buf := b } 100 30 with }
  -- (the statuses those of the engine's run on this text, the re-check's acceptance of this text)
  let g0 := { g0 with docs := g0.docs.modify 0 fun d =>
    { d with declStatus := some { dsts with gen? := some d.editGen, run? := some 1 },
             declFresh := some d.buf.lines.size } }
  let withEngine (e : EngineRun) : State :=
    LeanTests.Support.saidAt g0 0 fun d v =>
      { v with engine := some (e, d.editGen), run := some 1,
               check := some (.accepted, d.editGen) }
  let glyphs (st : State) := [0, 2].map fun l => (Chrome.declMark st l).map (·.1)
  check "tab states: the gutter of a file checked without the project's settings shows no tick \
      and no dash; what was found (a sorry) stays"
    (glyphs (withEngine .ready) == [some "✓✓", some "?"] &&
      glyphs (withEngine (.noProject "p")) == [none, some "?"])
    s!"{glyphs (withEngine .ready)} {glyphs (withEngine (.noProject "p"))}"

/-- The status bar's colours and the active tab's from one source. -/
def barColours (check : Check) : IO Unit := do
  let s := { base with engineRun := .ready, engineLabel := "supervised idle" }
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
