/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.TrustPolicy

/-!
# Workspace trust

These are properties of `Ideil.UI.TrustPolicy`. This pure decision is applied before each start by
the job interpreter and by the start path of the engine bridge:

* Restricted mode refuses exactly the effects that run the code of the folder. These are git,
  Lake, the engine, blueprint builds, and the server of the site of the folder.
* Trust that is switched off behaves as trusted.
* A trust record covers its folder and the items below it. It never covers a sibling with the
  same prefix.
* The environment value can switch trust off only in the ways that the module documents.

Each subprocess start goes through `allowed`. This is a property of the code that calls it
(`Ideil.UI.App.Jobs`, `Ideil.UI.EngineBridge`), which runs in `IO`. It is not proved here.

## Main statements

* `IdeilProofs.UI.TrustPolicy.allowed_restricted_iff`: in restricted mode, a command can run
  exactly when its effect runs no code of the folder.
* `IdeilProofs.UI.TrustPolicy.allowed_restricted_serveSite`: a site built in a restricted folder
  is never served.
* `IdeilProofs.UI.TrustPolicy.permits_unchecked`: trust that is switched off permits the same
  effects as trusted.
* `IdeilProofs.UI.TrustPolicy.coversOne_iff`: a record covers its own path and the paths below
  it, at a `/`.
* `IdeilProofs.UI.TrustPolicy.decide_store`: with trust on, a path is trusted exactly when a
  record covers it, and it is restricted if not.
* `IdeilProofs.UI.TrustPolicy.remembers_iff`: a remembered **Stay restricted** matches exactly
  the recorded paths. Thus it never applies to a folder in one of them. It is not a trust record
  (`decide` does not read it).
* `IdeilProofs.UI.TrustPolicy.mode_off_iff`: when `IDEIL_TRUST` switches trust off.
* `IdeilProofs.UI.TrustPolicy.mode_product_ne_off`: the product build (on by default, `off` not
  honored) never switches trust off. This statement is about the mode only. The records of the
  store are in the `trust` file of the settings folder. A variable that moves the whole settings
  folder (`IDEIL_HOME`) also moves that file.
-/

namespace IdeilProofs.UI.TrustPolicy

open Ideil.UI

/-- In restricted mode, command `c` can run exactly when its effect runs no code of the folder.
The table `Cmd.effect` gives the effect of each command. The unit tests check over each
constructor that the table names each subprocess that a command can start. This check is not
proved here. -/
theorem allowed_restricted_iff (c : Cmd) :
    allowed .restricted c = true ↔ c.effect.runsFolderCode = false := by
  simp [allowed, Trust.permits]

/-- The effects that run the code of the folder are git, Lake, the engine, blueprint builds and
the server of the site of the folder. All other effects do not run it, for example the terminal,
the tools of IDEiL and in-process work. -/
theorem runsFolderCode_iff (e : Effect) :
    e.runsFolderCode = true ↔ e = .git ∨ e = .lake ∨ e = .engine ∨ e = .blueprint ∨ e = .site := by
  cases e <;> simp [Effect.runsFolderCode]

/-- In a restricted folder, the server refuses a site built in that folder (the site of the
blueprint and a code site). The refused job still answers, with the message of restricted mode.
Thus the reducer does not wait without end. -/
theorem allowed_restricted_serveSite (d root : System.FilePath) :
    allowed .restricted (.io (.serveSite d)) = false ∧
      allowed .restricted (.io (.serveCodeSite root d)) = false ∧
      (AppJob.serveSite d).refusedAnswer = some (.siteServed d none (Trust.refusal .site)) := by
  simp [allowed, Trust.permits, Cmd.effect, AppJob.effect, Effect.runsFolderCode,
    AppJob.refusedAnswer]

/-- Trust that is switched off (`unchecked`) permits the same effects as a trusted folder. -/
theorem permits_unchecked : Trust.permits .unchecked = Trust.permits .trusted := by
  funext e
  simp [Trust.permits]

/-- Record `e` covers the canonical path `p` exactly when `p` is `e`, or `p` continues `e` after a
`/`. For example, the record `/a/b` covers `/a/b/c`, but not the sibling `/a/bc`. -/
theorem coversOne_iff (e p : String) :
    TrustStore.coversOne e p = true ↔ p = e ∨ ∃ r, p = e ++ "/" ++ r := by
  simp only [TrustStore.coversOne, Bool.or_eq_true, beq_iff_eq, String.startsWith_string_iff]
  refine or_congr Iff.rfl ⟨fun ⟨t, ht⟩ => ⟨String.ofList t, ?_⟩, fun ⟨r, hr⟩ => ⟨r.toList, ?_⟩⟩
  · apply String.toList_injective
    simp [← ht]
  · simp [hr]

/-- The record `/a/b` covers `/a/b/c` and not `/a/bc`. -/
example : TrustStore.coversOne "/a/b" "/a/b/c" = true ∧
    TrustStore.coversOne "/a/b" "/a/bc" = false := by
  simp [TrustStore.coversOne]

/-- Take trust on (a store, with or without a file). Then the canonical path `p` is trusted exactly
when a record covers it, and it is restricted if not. It is never `unchecked`. -/
theorem decide_store (f : Option System.FilePath) (es : Array String) (p : String) :
    (TrustStore.decide (.store f) es p = .trusted ↔ ∃ e ∈ es, TrustStore.coversOne e p = true) ∧
      TrustStore.decide (.store f) es p ≠ .unchecked := by
  simp only [TrustStore.decide, TrustStore.covers, ← Array.any_eq_true']
  by_cases h : (es.any fun x => TrustStore.coversOne x p) = true <;> simp [h]

/-- A remembered **Stay restricted** (`TrustStore.remembers`) matches the canonical path `p`
exactly when `p` without its trailing `/` characters is one of the records. Thus, different from a
trust record, it never applies to a path below its own. -/
theorem remembers_iff (es : Array String) (p : String) :
    TrustStore.remembers es p = true ↔ TrustStore.dropSlashes p ∈ es := by
  simp [TrustStore.remembers]

/-- The remembered `/a/b` matches `/a/b` and `/a/b/`, not the folder `/a/b/c` inside it, which a
trust record `/a/b` would cover. -/
example : TrustStore.remembers #["/a/b"] "/a/b" = true ∧
    TrustStore.remembers #["/a/b"] "/a/b/" = true ∧
    TrustStore.remembers #["/a/b"] "/a/b/c" = false ∧
    TrustStore.coversOne "/a/b" "/a/b/c" = true := by
  simp [TrustStore.remembers, TrustStore.dropSlashes, TrustStore.coversOne]

/-- `IDEIL_TRUST` = `env?` switches trust off exactly in two cases:

* the value is `off` in a build that honors it (`offAllowed`);
* trust is off by default (`onByDefault = false`), and the value is unset, empty, or `off` in a
  build that does not honor it.

All other values, a relative path included, keep trust on (the check fails closed). -/
theorem mode_off_iff (env? : Option String) (dir? : Option System.FilePath)
    (onByDefault offAllowed : Bool) :
    TrustMode.of env? dir? onByDefault offAllowed = .off ↔
      (env? = some "off" ∧ offAllowed = true) ∨
        ((env? = none ∨ env? = some "" ∨ (env? = some "off" ∧ offAllowed = false)) ∧
          onByDefault = false) := by
  unfold TrustMode.of TrustMode.of.byDefault
  rcases env? with _ | v
  · cases onByDefault <;> simp
  · by_cases hv : v = "off"
    · subst hv; cases offAllowed <;> cases onByDefault <;> simp
    · by_cases he : v = ""
      · subst he; cases onByDefault <;> simp
      · have : v.isEmpty = false := by simpa using he
        cases onByDefault <;>
          simp only [this, Bool.false_eq_true, ↓reduceIte, String.startsWith_string_iff,
            String.reduceToList, ↓Char.isValue, Option.some.injEq, hv, false_and, reduceCtorEq, he,
            or_self, and_true, Bool.true_eq_false, and_self, iff_false, ne_eq] <;>
          split <;> simp

/-- The product build (trust on by default, `off` not honored) never switches trust off. This is
true for all values `env?` of the trust variable and `dir?` of the settings folder. Thus its mode
is a store (`.store`), with or without a file. The statement does not say which folders that store
trusts. A variable that moves the whole settings folder (`IDEIL_HOME`) also moves its `trust` file.

The statement is about `TrustMode.of` with the two values of the product (on by default, `off` not
honored). Two items are outside it. The first is that the product gives those values. The second
is the override that `Ideil.Project.Trust.mode` reads first, which only unit tests set. -/
theorem mode_product_ne_off (env? : Option String) (dir? : Option System.FilePath) :
    TrustMode.of env? dir? true false ≠ .off := by
  intro h
  rcases (mode_off_iff env? dir? true false).1 h with ⟨-, h⟩ | ⟨-, h⟩ <;> simp at h

/-- In the test build `IDEIL_TRUST=off` does switch trust off, so `mode_off_iff`'s first case is
reachable. -/
example (dir? : Option System.FilePath) : TrustMode.of (some "off") dir? true true = .off := by
  simp [TrustMode.of]

end IdeilProofs.UI.TrustPolicy
