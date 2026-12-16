/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.PixelChrome
import Ideil.UI.Panel

/-!
# What the hidden status bar said, said elsewhere

With the status bar hidden (the default) two of its items had no other place unless a panel or
page was open: a search in files that ends while its results are not shown, and a blueprint site
behind its sources while no site tab is open. A search that ends with its results off screen says
so on the message line (a toast while the bar is hidden); the activity bar's Blueprint item carries
a badge while the site is stale (the stale chapters' count, `!` for every chapter, the error colour
after a failed rebuild, `?` while a detected blueprint has no freshness verdict), and its hover
says the freshness.
-/

namespace LeanTests.HiddenBarSignals

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check)

/-- `s` with a search `id` running (its answer is expected). -/
def searching (s : State) (id : Nat) : State :=
  (s.setSearch fun st => { st with nextId := id }).startSearch "needle" |>.1

/-- The checks. -/
def run (check : Check) : IO Unit := do
  let s := PixelChrome.guiDocs 1280 800 #["/w/a.lean"]
  -- the search's end: a message while its results are not shown, none while they are
  let hidden := { (searching s 4) with build := { s.build with visible := false } }
  let (h, _) := (hidden.searchMsg (.searchDone 4 #[] { count := 0 })).getD (hidden, #[])
  check "hidden bar: a search that ends with its results off screen says so"
    (h.message.startsWith "Search finished: 0 results") h.message
  let s5 := searching s 5
  let shown : State :=
    { s5 with build := { s.build with visible := true }, panel := { s5.panel with tab := .search } }
  let (v, _) := (shown.searchMsg (.searchDone 5 #[] { count := 0 })).getD (shown, #[])
  check "hidden bar: a search whose results are shown says nothing more"
    (!v.message.startsWith "Search finished") v.message
  -- the Blueprint item's badge while the site is stale
  let stale := s.setFreshness (.stale #["Chapter A", "Chapter B"])
  check "hidden bar: a stale site puts its chapters' count on the Blueprint item"
    (PxSide.blueprintBadge? stale == some ("2", false)) s!"{PxSide.blueprintBadge? stale}"
  let all := { stale with bpAuto := { stale.bpAuto with allStale := true } }
  check "hidden bar: every chapter stale is `!`" (PxSide.blueprintBadge? all == some ("!", false))
    s!"{PxSide.blueprintBadge? all}"
  let failed := { stale with bpAuto := { stale.bpAuto with failedExit? := some 1 } }
  check "hidden bar: after a failed rebuild the badge is the error one"
    (PxSide.blueprintBadge? failed == some ("2", true)) ""
  check "hidden bar: a fresh or rebuilding site, and a folder without a blueprint, has no badge"
    ((PxSide.blueprintBadge? (s.setFreshness .fresh)).isNone &&
      (PxSide.blueprintBadge? (s.setFreshness .building)).isNone &&
      (PxSide.blueprintBadge? s).isNone) ""
  -- no verdict is not "up to date": a detected blueprint with unknown freshness says so
  let unknown := { s with blueprint := { s.blueprint with detected := true } }
  check "hidden bar: a detected blueprint whose freshness is unknown carries a `?` badge"
    (unknown.blueprint.freshness == .unknown &&
      PxSide.blueprintBadge? unknown == some ("?", false)) s!"{PxSide.blueprintBadge? unknown}"
  check "hidden bar: unknown freshness is worded, never an empty status text"
    (RunBlueprintFresh.label .unknown unknown.bpAuto == "freshness unknown" &&
      RunBlueprintFresh.label .fresh unknown.bpAuto == "") ""
  check "hidden bar: unknown freshness has an `unknown` banner, a fresh site none"
    ((RunBlueprintFresh.bannerText .unknown unknown.bpAuto).map (·.1) == some "unknown" &&
      (RunBlueprintFresh.bannerText .fresh unknown.bpAuto).isNone) ""
  let some p := (layout stale).px | check "hidden bar: a pixel layout" false ""; return
  let ops := PxSide.activityOps stale p
  check "hidden bar: the badge is drawn on the activity bar"
    (ops.any fun o => match o with | .text _ _ t _ _ _ => t == "2" | _ => false) ""
  check "hidden bar: the Blueprint item's hover says the site's freshness"
    ((PxTargets.tooltip?.tipOf stale "activity:blueprint").any
      fun t => (t.splitOn "stale:").length > 1) s!"{PxTargets.tooltip?.tipOf stale
        "activity:blueprint"}"

end LeanTests.HiddenBarSignals
