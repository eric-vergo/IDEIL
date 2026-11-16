/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Reach.CObjects

/-!
# The lists of the reach gate
-/

open Lean

namespace LeanTests.Reach

/-- The classes the gate checks. -/
def classes : Array Class := #[
  { name := "start", what := "starts a process", permit := true
    prims := #[``IO.Process.spawn]
    syms := #["lean_io_process_spawn", "ideil_sys_spawn", "ideil_pty_spawn"]
    allow := #[
      ⟨`Ideil.Rt.IO, `Ideil.Rt.IO.sysSpawn, .primitive,
        "the binding of posix_spawnp (c/ideil_spawn.c)"⟩,
      ⟨`Ideil.Rt.IO, `Ideil.Rt.IO.spawnUngated, .primitive,
        "the wrapper every child starts through"⟩,
      ⟨`Ideil.Rt.IO, `Ideil.Rt.IO.runUngated, .primitive, "spawn, drain and a time limit"⟩,
      ⟨`Ideil.Rt.Pty, `Ideil.Rt.sysPtySpawn, .primitive,
        "the binding of the pseudo-terminal's fork (c/ideil_pty.c)"⟩,
      ⟨`Ideil.Rt.Pty, `Ideil.Rt.Pty.spawnUngated, .primitive,
        "the terminal panel's child, on a pty"⟩,
      ⟨`Ideil.Rt.IO, `Ideil.Rt.IO.startGuard, .own,
        "/bin/sleep, the stopped leader of a build's group"⟩,
      ⟨`Ideil.Rt.IO, `Ideil.Rt.IO.descendants, .own, "/usr/bin/pgrep over IDEiL's own children"⟩,
      ⟨`Ideil.Rt.IO, `Ideil.Rt.IO.stopTree, .own, "/usr/bin/pgrep over IDEiL's own children"⟩,
      ⟨`Ideil.Rt.Proc, `Ideil.Rt.Proc.psSample, .own, "/bin/ps of a child's memory"⟩,
      ⟨`Ideil.Rt.Sysroot, `Ideil.Rt.askPrefix, .own,
        "IDEiL's own lean --print-prefix, its toolchain pinned, in `/`"⟩,
      ⟨`Ideil.Engine.External, `Ideil.Engine.External.sampleRss, .own,
        "/bin/ps of the servers' memory"⟩,
      ⟨`Ideil.Engine.Supervised, `Ideil.Engine.Supervised.defaultHardMb, .own,
        "/usr/sbin/sysctl hw.memsize"⟩,
      ⟨`Ideil.Project.CodeSite, `Ideil.Project.CodeSite.startOf?, .own,
        "/bin/ps of the generation lock's holder"⟩,
      ⟨`Ideil.Project.Viewer, `Ideil.Project.Viewer.available, .own, "/bin/launchctl managername"⟩,
      ⟨`Ideil.Project.Viewer, `Ideil.Project.Viewer.launch, .own,
        "IDEiL's own viewer, a served site's URL"⟩,
      ⟨`Ideil.Project.BuildVerify, `Ideil.Project.BuildVerify.verifySignature, .own,
        "/usr/bin/codesign on IDEiL's own bundle"⟩,
      ⟨`Ideil.Project.Library, `Ideil.Project.Library.runGit, .own,
        "git in a fresh repository of IDEiL's Library, sources from IDEiL's catalogue"⟩,
      ⟨`Ideil.Project.Library, `Ideil.Project.Library.ownGit, .own,
        "git in a repository of IDEiL's Library folder, never a folder the user opened"⟩,
      ⟨`Ideil.Kernel.Verify, `Ideil.Kernel.Verify.runWithTimeout, .own,
        "IDEiL's checker on an export IDEiL wrote, after a gated engine elaborated it"⟩,
      ⟨`Ideil.UI.App.Terminal, `Ideil.UI.spawnTermPty, .user,
        "the user's shell, started outside a restricted folder (termStart)"⟩,
      ⟨`Ideil.UI.App.Files, `Ideil.UI.openUrl, .user,
        "/usr/bin/open on a URL the scheme policy passed"⟩,
      ⟨`Ideil.Project.Tree, `Ideil.Project.Tree.trashWith, .user,
        "/usr/bin/trash on a path the user deletes"⟩,
      ⟨`Ideil.Engine.RuntimePins, `Ideil.Engine.SharedRuntime.readPins, .build,
        "shasum of the toolchain's runtime while IDEiL itself compiles; never at run time"⟩,
      ⟨`Ideil.Project.AutoBlueprintCore, `Ideil.Project.AutoBlueprintCore.scriptMain, .worker,
        "the extraction worker's entry under a project's own toolchain (`lean --run`): Lean's own `findSysroot`, which asks `lean --print-prefix` when `LEAN_SYSROOT` is unset"⟩] },
  { name := "load", what := "loads native code into this process", permit := true
    prims := #[`Lean.loadDynlib, `Lean.loadPlugin, `Lean.Dynlib.load, `Lean.Plugin.ofFilePath]
    syms := #["lean_dynlib_load", "lean_dynlib_get", "lean_dynlib_symbol_run_as_init",
      "lean_load_dynlib", "lean_load_plugin"]
    allow := #[
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.setupImports, .inner,
        "the plugins handed to Lean's import of a file's header; called by mkProcessor"⟩,
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.mkProcessor, .inner,
        "the built-in engine's processor; only Embedded.create, which takes the permit, makes one"⟩,
      ⟨`Ideil.Project.AutoBlueprintCore, `Ideil.Project.AutoBlueprintCore.extract, .inner,
        "the extraction's import of a project's modules; in IDEiL only the engine program's handler calls it, which takes the permit"⟩,
      ⟨`Ideil.Project.AutoBlueprintCore, `Ideil.Project.AutoBlueprintCore.scriptMain, .worker,
        "the extraction worker's entry under a project's own toolchain (`lean --run`), started behind a blueprint permit"⟩,
      ⟨`Lean4Lean.Replay, `Lean4Lean.Replay.replayFromFresh, .inner,
        "lean4lean's replay from a module's file; nothing in IDEiL calls it"⟩] },
  { name := "import", what := "imports compiled modules or runs their initializers", permit := true
    prims := #[`Lean.importModules, `Lean.importModulesCore, `Lean.withImportModules,
      `Lean.readModuleData, `Lean.readModuleDataParts, `Lean.enableInitializersExecution,
      `Lean.runInit]
    syms := #["lean_run_mod_init_core", "lean_run_init", "lean_run_init_attrs",
      "lean_read_module_data", "lean_read_module_data_parts"]
    allow := #[
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.initProcess, .noEffect,
        "switches initializer execution on once per process; it imports nothing"⟩,
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.setupImports, .inner,
        "initializers on for the import of a file's header; called by mkProcessor"⟩,
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.mkProcessor, .inner,
        "the built-in engine's processor; only Embedded.create, which takes the permit, makes one"⟩,
      ⟨`Ideil.Project.AutoBlueprintCore, `Ideil.Project.AutoBlueprintCore.extract, .inner,
        "the extraction's import of a project's modules; in IDEiL only the engine program's handler calls it, which takes the permit"⟩,
      ⟨`Ideil.Project.AutoBlueprintCore, `Ideil.Project.AutoBlueprintCore.scriptMain, .worker,
        "the extraction worker's entry under a project's own toolchain (`lean --run`), started behind a blueprint permit"⟩,
      ⟨`Lean4Lean.Replay, `Lean4Lean.Replay.replayFromFresh, .inner,
        "lean4lean's replay from a module's file; nothing in IDEiL calls it"⟩,
      ⟨`Lean4Lean.Replay, `Lean4Lean.Replay.replayFromImports, .inner,
        "lean4lean's replay from a module's imports; nothing in IDEiL calls it"⟩] },
  { name := "elab", what := "elaborates Lean text", permit := true
    prims := #[`Lean.Elab.runFrontend, `Lean.Elab.IO.processCommands,
      `Lean.Elab.IO.processCommandsIncrementally, `Lean.Elab.Frontend.processCommand,
      `Lean.Elab.Frontend.processCommands, `Lean.Elab.process, `Lean.Language.Lean.process,
      `Lean.Elab.Command.elabCommand, `Lean.Elab.Command.elabCommandTopLevel,
      `Lean.Elab.Command.elabDeclaration, `Lean.Elab.Term.elabTerm,
      `Lean.Elab.Term.elabTermEnsuringType, `Lean.Elab.Term.elabTermAndSynthesize,
      `Lean.Elab.Term.elabType, `Lean.Elab.Term.evalTerm, `Lean.Elab.Term.runTactic,
      `Lean.Elab.runTactic, `Lean.Elab.Tactic.evalTactic, `Lean.Elab.Tactic.evalTacticAt,
      `Lean.Elab.Tactic.run, `Lean.Elab.Tactic.elabTerm, `Lean.Elab.Tactic.runTermElab,
      `Lean.Elab.processHeader, `Lean.Elab.processHeaderCore, `Lean.addAndCompile,
      `Lean.compileDecl, `Lean.compileDecls, `Lean.Server.FileWorker.workerMain,
      `Lean.Server.Watchdog.watchdogMain]
    syms := #[]
    allow := #[
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.mkProcessor, .inner,
        "the built-in engine's processor; only Embedded.create, which takes the permit, makes one"⟩,
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.startRun, .inner,
        "elaborates the document an engine was given; a field of the engine Embedded.create returns"⟩,
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.elabAux, .inner,
        "the `#eval` display's helper commands, in the state after a command of the document"⟩,
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.interpEval, .inner,
        "the `#eval` display: one term in the state after a command of the document"⟩,
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.interpDiags, .inner,
        "the `#eval` display's messages for a finished run"⟩,
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.evalScratch, .inner,
        "the Scratchpad's commands after the document's last command; a field of the engine"⟩,
      ⟨`Ideil.Engine.Embedded.CodeActions, `Ideil.Engine.Embedded.runExactAt, .inner,
        "`exact?` at a goal of a snapshot"⟩,
      ⟨`Ideil.Engine.Embedded.CodeActions, `Ideil.Engine.Embedded.exactActionsAt, .inner,
        "the `exact?` code actions at a position"⟩,
      ⟨`Ideil.Engine.Embedded.CodeActions, `Ideil.Engine.Embedded.codeActionsAt, .inner,
        "the code actions at a position; a field of the engine"⟩,
      ⟨`Lean4Lean.Primitive,
        `Lean4Lean.Primitive._aux_Lean4Lean_Primitive___elabRules_Lean4Lean_Primitive_microQq_1, .build,
        "an elaborator of lean4lean's own source, run while lean4lean is compiled"⟩] },
  { name := "eval", what := "evaluates a constant of an environment", permit := true
    prims := #[`Lean.Environment.evalConst, `Lean.Environment.evalConstCheck, `Lean.evalConst,
      `Lean.evalConstCheck, `Lean.Meta.evalExpr, `Lean.Meta.evalExpr']
    syms := #["lean_eval_const", "lean_eval_main"]
    allow := #[
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.goalsAt, .inner,
        "the goals at a position, pretty-printed (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.tacticGoals, .inner,
        "the tactic goals at a position, pretty-printed (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded, `Ideil.Engine.Embedded.termGoal, .inner,
        "the term goal at a position, pretty-printed (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.CodeActions, `Ideil.Engine.Embedded.codeActionsAt, .inner,
        "the code actions of Lean's server for a position (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.CodeActions, `Ideil.Engine.Embedded.exactActionsAt, .inner,
        "the `exact?` code actions at a position (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.CodeActions, `Ideil.Engine.Embedded.runExactAt, .inner,
        "`exact?` at a goal of a snapshot (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.Completion, `Ideil.Engine.Embedded.completionsAt, .inner,
        "the completions of Lean's server at a position (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.GoalHover, `Ideil.Engine.Embedded.goalPartHover, .inner,
        "the hover of a part of a goal (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.GoalHover, `Ideil.Engine.Embedded.hoverGoalTerm, .inner,
        "the hover of a term of a goal (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.GoalHover, `Ideil.Engine.Embedded.hoverInExpr, .inner,
        "the docstring and type of a constant in a goal (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.Goals, `Ideil.Engine.Embedded.goalToPlain, .inner,
        "a goal as text (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.Goals, `Ideil.Engine.Embedded.goalsStructuredAt, .inner,
        "the goals at a position with their hypotheses (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.Goals, `Ideil.Engine.Embedded.ppAt, .inner,
        "an expression pretty-printed in a snapshot's context (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.Goals, `Ideil.Engine.Embedded.ppLetValue, .inner,
        "a `let` value pretty-printed (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.Goals, `Ideil.Engine.Embedded.tacticGoalsStructured, .inner,
        "the tactic goals with their hypotheses (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.Goals, `Ideil.Engine.Embedded.termGoalStructured, .inner,
        "the term goal with its hypotheses (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.Requests, `Ideil.Engine.Embedded.hoverAt, .inner,
        "the hover of Lean's server at a position (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.Spans, `Ideil.Engine.Embedded.ppExprSpans, .inner,
        "an expression pretty-printed with its coloured spans (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Engine.Embedded.Status, `Ideil.Engine.Embedded.auditDecls, .inner,
        "the axioms and types of a finished file's declarations, pretty-printed (reads a snapshot of the built-in engine)"⟩,
      ⟨`Ideil.Project.AutoBlueprintCore, `Ideil.Project.AutoBlueprintCore.signatureOf, .inner,
        "a declaration's signature, pretty-printed in the imported environment of the extraction"⟩,
      ⟨`Ideil.Project.AutoBlueprintCore, `Ideil.Project.AutoBlueprintCore.hoversOf, .inner,
        "the docstrings of the constants a statement names, in the extraction's environment"⟩,
      ⟨`Ideil.Project.AutoBlueprintCore, `Ideil.Project.AutoBlueprintCore.nodeOf, .inner,
        "one declaration's node of the extraction"⟩,
      ⟨`Ideil.Project.AutoBlueprintCore, `Ideil.Project.AutoBlueprintCore.extractFrom, .inner,
        "the extraction over an imported environment"⟩,
      ⟨`Ideil.Project.AutoBlueprintCore, `Ideil.Project.AutoBlueprintCore.extract, .inner,
        "the extraction's import of a project's modules; in IDEiL only the engine program's handler calls it, which takes the permit"⟩,
      ⟨`Ideil.Project.AutoBlueprintCore, `Ideil.Project.AutoBlueprintCore.scriptMain, .worker,
        "the extraction worker's entry under a project's own toolchain (`lean --run`), started behind a blueprint permit"⟩] },
  { name := "read", what := "opens a file", permit := false
    prims := #[``IO.FS.Handle.mk]
    syms := #["lean_io_prim_handle_mk", "ideil_sys_open"]
    allow := #[] },
  { name := "list", what := "lists a folder", permit := false
    prims := #[``System.FilePath.readDir]
    syms := #["lean_io_read_dir", "ideil_sys_list_dir"]
    allow := #[] },
  { name := "mint", what := "makes or installs a permit outside the trust decision", permit := false
    direct := true
    prims := #[`Ideil.Rt.Permit.ofInvocation, `Ideil.Rt.Permit.installTrustDecision, ``unsafeCast]
    ctorsOf := #[`Ideil.Rt.Permit]
    syms := #[]
    allow := #[
      ⟨`Ideil.Rt.Permit, `Ideil.Rt.Permit, .own,
        "the structure's generated declarations (recursor, projections): they take a permit apart, none makes one"⟩,
      ⟨`Ideil.Rt.Permit, `Ideil.Rt.Permit.ask, .own,
        "the one way to a permit: it asks the installed trust decision"⟩,
      ⟨`Ideil.Rt.Permit, `Ideil.Rt.Permit.installTrustDecision, .primitive, "its definition"⟩,
      ⟨`Ideil.Rt.Permit, `Ideil.Rt.Permit.ofInvocation, .primitive, "its definition"⟩,
      ⟨`Ideil.Project.Trust, `Ideil.Project.Trust.initFn, .own,
        "the one installation: the module's `initialize`, which installs `Trust.decide`"⟩,
      ⟨`EngineMain, `cliPermit, .own, "a file named on ideil-engine's command line"⟩,
      ⟨`EngineMain, `serve, .own, "a worker started by a supervisor that held the permit"⟩] },
  { name := "hole", what := "reads the test build's one-gate-open switch", permit := false
    direct := true
    prims := #[`Ideil.Rt.TestHooks.holeOpen]
    syms := #[]
    allow := #[
      ⟨`Ideil.Rt.TestHooks, `Ideil.Rt.TestHooks.holeOpen, .primitive, "its definition"⟩,
      ⟨`Ideil.Project.Trust, `Ideil.Project.Trust.lets, .test,
        "engine, lake, git, blueprint: the one function every start-deciding check asks"⟩,
      ⟨`Ideil.Project.Ilean, `Ideil.Project.Ilean.insideRoot, .test,
        "symbols: the symbol index stays inside the folder"⟩,
      ⟨`Ideil.Project.CodeSiteStatements, `Ideil.Project.CodeSiteStatements.texFilesRead, .test,
        "tex: TeX files inside the blueprint"⟩,
      ⟨`Ideil.UI.App.Files, `Ideil.UI.imageVerdict, .test,
        "image: the manifest, a regular file in the folder"⟩] }]

/-- The `@[extern]` bindings of symbols no object of `c/` defines: declaration, symbol, why. -/
def externAllow : Array (Name × String × String) := #[]

/-- The `@[export]` declarations: declaration, symbol, why C may call it. -/
def exportAllow : Array (Name × String × String) := #[]

/-- The sensitive imports of the C objects, each with its reason. -/
def cSites : Array CEntry := #[]

/-- The flagged texts in the C objects' string constants, each with its reason. -/
def cStrings : Array CEntry := #[]

end LeanTests.Reach
