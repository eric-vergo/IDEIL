/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.TrustPrompt

/-!
# Blueprint: Migrate Comparator Layout…

The checks of `Ideil/UI/RunComparatorMigrate.lean`, the reducer side of the generator's
migration of a single-challenge Comparator layout (the generator's own run is checked on a real
project by `LeanTests.AutoBlueprint.realLayoutCheck`):

1. In a trusted folder the palette command sends only the dry run
   (`AppJob.comparatorMigrate root false`); restricted, it sends nothing and opens the trust
   prompt.
2. The dry run's answer opens `[Move Files] [Cancel]` with **Cancel selected**, listing the
   generator's lines with control characters marked and a long list cut; Enter and Esc close it
   and send nothing; **Move Files** (a press on it) sends the migration itself.
3. A failed dry run, a project not in that layout and a refusal open no dialog and say why; the
   moves' answer says what happened; the job is a `blueprint` effect refused with an answer.
4. The message line of a refused generation names the palette command.
-/

namespace LeanTests.ComparatorMigrate

open LeanTests.Support (Check evs cmd hasJob)
open LeanTests.TrustPrompt (base answered pressButton)
open Ideil.UI Ideil.Term

/-- The checks (see the module docstring). -/
def run (check : Check) : IO Unit := do
  let plain := base false
  -- 1. the command: the dry run only
  let (_, c1) := cmd plain .blueprintMigrateComparator
  check "migrate comparator: the command sends the dry run only"
    (hasJob c1 (· == .comparatorMigrate "/w/proj" false) &&
      !hasJob c1 (· == .comparatorMigrate "/w/proj" true)) s!"{repr c1}"
  let (r, _) := answered (evs (base) [.focus false]).1
  let (r, _) := LeanTests.Support.keys r [.esc]  -- Stay restricted
  let (r, cr) := cmd r .blueprintMigrateComparator
  check "migrate comparator, restricted: nothing sent, the trust prompt opens"
    (!hasJob cr (· matches .comparatorMigrate ..) &&
      r.dialog?.any (·.body.extract 0 2 == State.migrateWhy)) s!"{repr cr}"
  -- 2. the dry run's answer: the question, Cancel selected
  let lines := #["git mv Comparator/Challenge.lean Comparator/Main/Challenge.lean",
    "git mv Comparator/Solution.lean Comparator/Main/Solution.lean",
    "move comparator.json to Comparator/Main/comparator.json\x07"]
  let (a, _) := evs plain [.app (.comparatorMigrated "/w/proj" false true lines)]
  let d := a.dialog?
  check "migrate comparator: the dry run's changes are listed, Move Files or Cancel, Cancel \
      selected"
    (d.any fun d => d.buttons.map (·.1) == #["Move Files", "Cancel"] && d.sel == 1 &&
      d.body.contains lines[0]! && d.body.contains lines[1]! &&
      !d.body.any (·.any (· == Char.ofNat 7))) s!"{repr d}"
  let many := (List.range 40).toArray.map (s!"rename file {·}")
  let (am, _) := evs plain [.app (.comparatorMigrated "/w/proj" false true many)]
  check "migrate comparator: a long list is cut and says how many lines are left out"
    (am.dialog?.any fun d => d.body.size < 30 &&
      d.body.contains s!"… and {40 - State.migrateShownLines} more lines") s!"{repr am.dialog?}"
  let (e, ce) := LeanTests.Support.keys a [.enter]
  let (x, cx) := LeanTests.Support.keys a [.esc]
  check "migrate comparator: Enter (on Cancel) and Esc close the question and send nothing"
    (e.dialog?.isNone && x.dialog?.isNone && !hasJob ce (· matches .comparatorMigrate ..) &&
      !hasJob cx (· matches .comparatorMigrate ..)) s!"{repr ce} {repr cx}"
  let (_, cm) := pressButton a "Move Files"
  check "migrate comparator: Move Files sends the migration itself"
    (hasJob cm (· == .comparatorMigrate "/w/proj" true)) s!"{repr cm}"
  -- 3. the other answers say why, and open nothing
  let (f, _) := evs plain [.app (.comparatorMigrated "/w/proj" false false
    #["Blueprint: the project has no single-challenge Comparator layout to migrate"])]
  let (g, _) := evs plain [.app (.comparatorMigrated "/w/proj" false false #["vbp: no such file"])]
  check "migrate comparator: nothing to migrate or a failed dry run says why, no question"
    (f.dialog?.isNone && g.dialog?.isNone &&
      (f.message.splitOn "no single-challenge Comparator layout").length == 2 &&
      (g.message.splitOn "dry run failed: vbp: no such file").length == 2)
    s!"{f.message} / {g.message}"
  let (m, _) := evs plain [.app (.comparatorMigrated "/w/proj" true true
    (lines.push "the layout follows the rules"))]
  let (n, _) := evs plain [.app (.comparatorMigrated "/w/proj" true false #["git: failed"])]
  check "migrate comparator: the moves' answer says what happened"
    ((m.message.splitOn "moved into Comparator/Main/").length == 2 &&
      (n.message.splitOn "migration failed: git: failed").length == 2 && m.dialog?.isNone)
    s!"{m.message} / {n.message}"
  let j : AppJob := .comparatorMigrate "/w/proj" true
  check "migrate comparator: a blueprint effect, refused with an answer"
    (j.effect == .blueprint && !allowed .restricted (.io j) &&
      j.refusedAnswer == some (.comparatorMigrated "/w/proj" true false
        #[Trust.refusal .blueprint])) ""
  -- 4. the refusal names the palette command
  check "migrate comparator: a refused generation names the palette command"
    (((ComparatorText.legacyText "Comparator/Challenge.lean").splitOn
      "Blueprint: Migrate Comparator Layout… shows the moves and asks").length == 2) ""

end LeanTests.ComparatorMigrate
