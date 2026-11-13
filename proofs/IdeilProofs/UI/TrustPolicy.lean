/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.TrustPolicy

/-!
# Workspace trust

Properties of `Ideil.UI.TrustPolicy`, the pure decision that the job interpreter and the engine
bridge's start path apply before anything starts: restricted mode refuses exactly the effects
that run the folder's code (git, Lake, the engine, blueprint builds, serving the folder's site),
switched-off trust behaves as trusted, a trust record covers its folder and what lies below it
and never a sibling with the same prefix, and the environment value can switch trust off only in
the ways the module documents.

That every subprocess start goes through `allowed` is a property of the code that calls it
(`Ideil.UI.App.Jobs`, `Ideil.UI.EngineBridge`), which runs in `IO`; it is not proved here.

## Main statements

* `IdeilProofs.UI.TrustPolicy.allowed_restricted_iff`: in restricted mode a command may run
  exactly when its effect runs none of the folder's code.
* `IdeilProofs.UI.TrustPolicy.allowed_restricted_serveSite`: a site built inside a restricted
  folder is never served.
* `IdeilProofs.UI.TrustPolicy.permits_unchecked`: switched-off trust permits what trusted does.
* `IdeilProofs.UI.TrustPolicy.coversOne_iff`: a record covers its own path and the paths below
  it, at a `/`.
* `IdeilProofs.UI.TrustPolicy.decide_store`: with trust on, a path is trusted exactly when a
  record covers it, and restricted otherwise.
* `IdeilProofs.UI.TrustPolicy.mode_off_iff`: when `IDEIL_TRUST` switches trust off.
* `IdeilProofs.UI.TrustPolicy.mode_product_ne_off`: the product build (on by default, `off` not
  honoured) never switches trust off.
-/

namespace IdeilProofs.UI.TrustPolicy

open Ideil.UI

/-- In restricted mode command `c` may run exactly when its effect runs none of the folder's
code. Which effect a command has is `Cmd.effect`'s table; that the table names every subprocess
a command can start is checked by the unit tests over every constructor, not here. -/
theorem allowed_restricted_iff (c : Cmd) :
    allowed .restricted c = true ↔ c.effect.runsFolderCode = false := by
  sorry

/-- The effects that run the folder's code are git, Lake, the engine, blueprint builds and
serving the folder's site; the terminal, IDEiL's own tools and in-process work are not. -/
theorem runsFolderCode_iff (e : Effect) :
    e.runsFolderCode = true ↔ e = .git ∨ e = .lake ∨ e = .engine ∨ e = .blueprint ∨ e = .site := by
  sorry

/-- Serving a site built inside a restricted folder is refused (both the blueprint's site and a
code site), and the refused job still answers, with restricted mode's message, so the reducer is
not left waiting. -/
theorem allowed_restricted_serveSite (d root : System.FilePath) :
    allowed .restricted (.io (.serveSite d)) = false ∧
      allowed .restricted (.io (.serveCodeSite root d)) = false ∧
      (AppJob.serveSite d).refusedAnswer = some (.siteServed d none (Trust.refusal .site)) := by
  sorry

/-- Trust switched off (`unchecked`) permits every effect that a trusted folder permits, which is
every effect: behaviour is as before trust existed. -/
theorem permits_unchecked : Trust.permits .unchecked = Trust.permits .trusted := by
  sorry

/-- Record `e` covers the canonical path `p` exactly when `p` is `e` or continues it after a `/`:
the record `/a/b` covers `/a/b/c` but not the sibling `/a/bc`. -/
theorem coversOne_iff (e p : String) :
    TrustStore.coversOne e p = true ↔ p = e ∨ ∃ r, p = e ++ "/" ++ r := by
  sorry

/-- The record `/a/b` covers `/a/b/c` and not `/a/bc`. -/
example : TrustStore.coversOne "/a/b" "/a/b/c" = true ∧
    TrustStore.coversOne "/a/b" "/a/bc" = false := by
  sorry

/-- With trust on (a store, with or without a file), the canonical path `p` is trusted exactly when
some record covers it, and restricted otherwise; it is never `unchecked`. -/
theorem decide_store (f : Option System.FilePath) (es : Array String) (p : String) :
    (TrustStore.decide (.store f) es p = .trusted ↔ ∃ e ∈ es, TrustStore.coversOne e p = true) ∧
      TrustStore.decide (.store f) es p ≠ .unchecked := by
  sorry

/-- `IDEIL_TRUST` = `env?` switches trust off exactly when it is `off` in a build that honours it
(`offAllowed`), or when it is unset or empty and trust is off by default. Any other value,
including a relative path, keeps trust on (failing closed). -/
theorem mode_off_iff (env? : Option String) (dir? : Option System.FilePath)
    (onByDefault offAllowed : Bool) :
    TrustMode.of env? dir? onByDefault offAllowed = .off ↔
      (env? = some "off" ∧ offAllowed = true) ∨
        ((env? = none ∨ env? = some "" ∨ (env? = some "off" ∧ offAllowed = false)) ∧
          onByDefault = false) := by
  sorry

/-- The product build (trust on by default, `off` not honoured) never switches trust off, whatever
the environment says. -/
theorem mode_product_ne_off (env? : Option String) (dir? : Option System.FilePath) :
    TrustMode.of env? dir? true false ≠ .off := by
  sorry

/-- In the test build `IDEIL_TRUST=off` does switch trust off, so `mode_off_iff`'s first case is
reachable. -/
example (dir? : Option System.FilePath) : TrustMode.of (some "off") dir? true true = .off := by
  sorry

end IdeilProofs.UI.TrustPolicy
