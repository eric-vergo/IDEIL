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
proved here; neither is `localFilters`, the reading of the driver names, whose loop over git's
output is a `for` with `continue` over an array.

## Main statements

* `IdeilProofs.Project.Git.guardedArgs_fsmonitor`: every call starts `-c core.fsmonitor=false`.
* `IdeilProofs.Project.Git.guardedArgs_filters`: every driver's switch-off options are in the call.
* `IdeilProofs.Project.Git.guardedArgs_textconv`: `diff` and `show` get `--no-textconv`.
* `IdeilProofs.Project.Git.guardedArgs_bad_filter`: a driver name `-c` cannot carry means no call.
-/

namespace IdeilProofs.Project.Git

open Ideil.Project.Git

/-- Every guarded call starts with `-c core.fsmonitor=false`, before the subcommand, so git never
starts the repository's file-system monitor. -/
theorem guardedArgs_fsmonitor (fs args argv : Array String) (full : Bool)
    (h : guardedArgs fs args full = some argv) :
    argv.toList.take 2 = ["-c", "core.fsmonitor=false"] := by
  sorry

/-- Every filter driver the repository defines is switched off in the call (its `clean`, `smudge`
and `process` set to nothing, `required` to false), before the subcommand. -/
theorem guardedArgs_filters (fs args argv : Array String) (full : Bool)
    (h : guardedArgs fs args full = some argv) (n : String) (hn : n ∈ fs) :
    ∀ x ∈ filterOffArgs n, x ∈ argv := by
  sorry

/-- `diff` and `show` get `--no-textconv`, right after the subcommand, so no text converter the
repository names runs. -/
theorem guardedArgs_textconv (fs args argv : Array String) (full : Bool)
    (h : guardedArgs fs args full = some argv) (hs : args[0]? = some "diff" ∨ args[0]? = some "show") :
    "--no-textconv" ∈ argv := by
  sorry

/-- A driver name that a `-c` option would not carry intact (an `=`, a control character, a
U+FFFD) means no call. -/
theorem guardedArgs_bad_filter (fs args : Array String) (full : Bool) (n : String)
    (hn : n ∈ fs) (hb : filterNameOk n = false) : guardedArgs fs args full = none := by
  sorry

/-- A `status` call with one filter driver: the call is made, with the monitor and the driver
switched off and submodules' work trees not looked into. -/
example : guardedArgs #["lfs"] #["status", "-z"] =
    some #["-c", "core.fsmonitor=false", "-c", "filter.lfs.clean=", "-c", "filter.lfs.smudge=",
      "-c", "filter.lfs.process=", "-c", "filter.lfs.required=false", "status",
      "--ignore-submodules=dirty", "-z"] := by
  sorry

end IdeilProofs.Project.Git
