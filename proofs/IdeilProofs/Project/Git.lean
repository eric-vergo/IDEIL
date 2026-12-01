/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Git

/-!
# Git calls

Properties of `Ideil.Project.Git.guardedArgs`, the arguments of every git call IDEiL makes on its
own: each starts with `-c core.fsmonitor=false`, switches off every filter driver the repository
defines, and gives `diff` and `show` `--no-textconv`; a driver name that `-c` cannot carry means no
call at all. That every such call goes through `guardedArgs` (`Git.git`) runs in `IO` and is not
proved here; neither is `localFilters`, the pure reading of the driver names from git's output
(that it names every driver of a `local` or `worktree` entry), on which the switch-off rests.

## Main statements

* `IdeilProofs.Project.Git.guardedArgs_fsmonitor`: every call starts `-c core.fsmonitor=false`.
* `IdeilProofs.Project.Git.guardedArgs_filters`: every driver's switch-off options come before the
  subcommand.
* `IdeilProofs.Project.Git.guardedArgs_textconv`: `diff` and `show` get `--no-textconv` right after
  the subcommand.
* `IdeilProofs.Project.Git.guardedArgs_bad_filter`: a driver name `-c` cannot carry means no call.
-/

namespace IdeilProofs.Project.Git

open Ideil.Project.Git

/-- A guarded call is the base options, every driver's switch-off options, then the rest. -/
private theorem shape (fs args argv : Array String) (full : Bool)
    (h : guardedArgs fs args full = some argv) :
    fs.all filterNameOk = true ∧ ∃ rest, argv = baseArgs ++ fs.flatMap filterOffArgs ++ rest := by
  unfold guardedArgs at h
  split at h
  · simp at h
  · rename_i hf
    simp only [Option.some.injEq] at h
    exact ⟨by simpa using hf, _, h.symm⟩

/-- Every guarded call starts with `-c core.fsmonitor=false`, before the subcommand, so git never
starts the repository's file-system monitor. -/
theorem guardedArgs_fsmonitor (fs args argv : Array String) (full : Bool)
    (h : guardedArgs fs args full = some argv) :
    argv.toList.take 2 = ["-c", "core.fsmonitor=false"] := by
  obtain ⟨-, rest, rfl⟩ := shape fs args argv full h
  simp [baseArgs]

/-- Every filter driver the repository defines is switched off (its `clean`, `smudge` and
`process` set to nothing, `required` to false) before the subcommand: the call is the base options,
then every driver's switch-off options, then the rest, which starts with the subcommand (as git
reads `-c` options only before it). -/
theorem guardedArgs_filters (fs args argv : Array String) (full : Bool)
    (h : guardedArgs fs args full = some argv) :
    ∃ rest, argv = baseArgs ++ fs.flatMap filterOffArgs ++ rest ∧ rest[0]? = args[0]? := by
  unfold guardedArgs at h
  split at h
  · simp at h
  simp only [Option.some.injEq] at h
  subst h
  refine ⟨_, rfl, ?_⟩
  cases args using Array.casesOn with
  | mk l =>
    cases l with
    | nil => simp
    | cons a t => split <;> (try split) <;> (try split) <;> simp_all

/-- `diff` and `show` get `--no-textconv` right after the subcommand (the call's rest after the
base and switch-off options is the subcommand, then `--no-textconv`), so no text converter the
repository names runs. -/
theorem guardedArgs_textconv (fs args argv : Array String) (full : Bool)
    (h : guardedArgs fs args full = some argv)
    (hs : args[0]? = some "diff" ∨ args[0]? = some "show") :
    ∃ rest, argv = baseArgs ++ fs.flatMap filterOffArgs ++ rest ∧
      rest.toList.take 2 = [(args[0]?).getD "", "--no-textconv"] := by
  unfold guardedArgs at h
  split at h
  · simp at h
  simp only [Option.some.injEq] at h
  subst h
  refine ⟨_, rfl, ?_⟩
  cases args using Array.casesOn with
  | mk l =>
    cases l with
    | nil => simp at hs
    | cons a t => rcases hs with hs | hs <;> simp_all

/-- A driver name that a `-c` option would not carry intact (an `=`, a control character, a
U+FFFD) means no call. -/
theorem guardedArgs_bad_filter (fs args : Array String) (full : Bool) (n : String)
    (hn : n ∈ fs) (hb : filterNameOk n = false) : guardedArgs fs args full = none := by
  unfold guardedArgs
  have : fs.all filterNameOk = false := by
    rw [Bool.eq_false_iff]; intro h
    rw [Array.all_eq_true'] at h
    simp [h n hn] at hb
  simp [this]

/-- A `status` call with one filter driver: the call is made, with the monitor and the driver
switched off and submodules' work trees not looked into. -/
example : guardedArgs #["lfs"] #["status", "-z"] =
    some #["-c", "core.fsmonitor=false", "-c", "filter.lfs.clean=", "-c", "filter.lfs.smudge=",
      "-c", "filter.lfs.process=", "-c", "filter.lfs.required=false", "status",
      "--ignore-submodules=dirty", "-z"] := by
  simp only [guardedArgs, filterNameOk, ↓Char.isValue, String.all_bool_eq, ge_iff_le,
    List.size_toArray, List.length_cons, List.length_nil, Nat.zero_add, List.all_toArray',
    List.all_cons, String.reduceToList, Char.reduceBNe, Char.reduceToNat, Nat.reduceLeDiff,
    decide_true, Bool.and_self, Nat.reduceBNe, List.all_nil, Bool.not_true, Bool.false_eq_true,
    ↓reduceIte, baseArgs, List.flatMap_toArray, filterOffArgs, List.flatMap_cons, List.flatMap_nil,
    List.append_nil, List.append_toArray, List.cons_append, List.nil_append, List.isEmpty_toArray,
    List.isEmpty_cons, Array.getD_eq_getD_getElem?, Nat.reduceAdd, Nat.zero_lt_succ, getElem?_pos,
    List.getElem_toArray, List.getElem_cons_zero, Option.getD_some, String.reduceBEq, Bool.or_self,
    BEq.rfl, Bool.not_false, Array.append_singleton, List.push_toArray, List.extract_toArray,
    List.extract_eq_take_drop, Nat.add_one_sub_one, List.drop_succ_cons, List.drop_zero,
    List.take_succ_cons, List.take_nil, Option.some.injEq, Array.mk.injEq, List.cons.injEq,
    and_true, true_and]
  refine ⟨rfl, rfl, rfl, rfl⟩

end IdeilProofs.Project.Git
