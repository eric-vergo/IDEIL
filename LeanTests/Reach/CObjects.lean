/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Reach.Rules

/-!
# What the compiled C and Objective-C may call

The Lean side of the reach gate ends at the `@[extern]` bindings. This module holds the other
side to a record: for every object built from `c/`, the symbols it imports and the symbols it
defines (`nm`), compared with `scripts/c-symbols.txt`. An import the record does not have fails,
whatever its name, so a start or load function nobody thought to list (`forkpty`, `execvP`,
`wordexp`, a raw `syscall`, a class looked up by name) is seen as soon as it is linked. Since an
Objective-C message is sent through a stub named after its selector, the record also holds
every selector a file sends.

On top of the record, an import that starts a process, looks a function or class up by name,
opens a file or lists a folder (`sensitive`) needs an entry with its reason in `Allow.lean`; the
string constants of every object are scanned for the names such a lookup would be given
(`stringTokens`); and no object may hold a supervisor-call instruction (a system call made
without the C library).

## What this does not see

* Which function of an object uses an import, and how often (`scripts/spawn-check.py` counts the
  names per function in the source text).
* A name built at run time (characters put together, a string read from a file) and handed to
  an import the object is allowed, such as `dlsym` in the engine's launcher or a message sent
  with a selector made at run time.
* Code that is not built from `c/`: the toolchain's runtime, raylib and the system frameworks
  the programs link.

## Main definitions

* `Objects.read`: the built objects' imports, definitions, flagged strings and instructions.
* `sensitive`: the class of an imported symbol that needs a reason.
* `Objects.problems`: the comparison with the record and the lists.
-/

open Lean

namespace LeanTests.Reach

/-- The record of the objects' symbols. -/
def recordFile : System.FilePath := "scripts" / "c-symbols.txt"

/-- The sources of `c/` no build of the tree compiles, with the reason. -/
def notBuilt : Array (String × String) := #[
  ("ideil_aeguard.c", "a test-only library the GUI harness compiles itself; never linked")]

/-- The imports that start a process. -/
def startSymbols : Array String := #[
  "posix_spawn", "posix_spawnp", "fork", "vfork", "forkpty", "daemon", "execl", "execle",
  "execlp", "execv", "execve", "execvp", "execvP", "execvpe", "fexecve", "system", "popen",
  "wordexp", "syscall", "__syscall", "LSOpenCFURLRef", "LSOpenFromURLSpec",
  "OBJC_CLASS_$_NSTask", "OBJC_CLASS_$_NSWorkspace", "OBJC_CLASS_$_NSUserScriptTask",
  "OBJC_CLASS_$_NSUserUnixTask", "OBJC_CLASS_$_NSUserAppleScriptTask",
  "OBJC_CLASS_$_NSUserAutomatorTask", "OBJC_CLASS_$_NSAppleScript",
  "lean_io_process_spawn"]

/-- The imports that find or load code by a name given at run time. -/
def lookupSymbols : Array String := #[
  "dlopen", "dlopen_preflight", "dlsym", "NSClassFromString", "NSSelectorFromString",
  "objc_getClass", "objc_lookUpClass", "objc_getRequiredClass", "objc_getMetaClass",
  "sel_registerName", "sel_getUid", "method_setImplementation",
  "method_exchangeImplementations", "class_getInstanceMethod", "class_getClassMethod",
  "class_addMethod", "class_replaceMethod", "objc_allocateClassPair",
  "imp_implementationWithBlock", "CFBundleLoadExecutable",
  "CFBundleGetFunctionPointerForName", "NSAddImage", "OBJC_CLASS_$_NSInvocation",
  "lean_load_dynlib", "lean_load_plugin", "lean_dynlib_load", "lean_dynlib_get",
  "lean_dynlib_symbol_run_as_init", "lean_run_init", "lean_run_mod_init_core",
  "lean_eval_const"]

/-- The imports that open a file by path. -/
def readSymbols : Array String := #[
  "open", "openat", "fopen", "freopen", "LoadImage", "LoadImageRaw", "LoadImageAnim",
  "LoadTexture", "LoadFileData", "LoadFileText", "LoadFont", "LoadFontEx", "LoadShader",
  "CGDataProviderCreateWithFilename", "CGDataProviderCreateWithURL",
  "CGImageSourceCreateWithURL", "CTFontManagerRegisterFontsForURL",
  "CTFontManagerCreateFontDescriptorsFromURL", "lean_io_prim_handle_mk"]

/-- The imports that list a folder. -/
def listSymbols : Array String := #[
  "opendir", "fdopendir", "readdir", "readdir_r", "scandir", "nftw", "ftw", "fts_open",
  "fts_read", "getdirentries", "getattrlistbulk", "glob", "lean_io_read_dir"]

/-- The class of an imported symbol that needs a reason (`start`, `lookup`, `read`, `list`), by
its name without the leading underscore; a message's class by its selector. -/
def sensitive (sym : String) : Option String :=
  let s := if sym.startsWith "_" then (sym.drop 1).toString else sym
  let stub := "objc_msgSend$"
  if s.startsWith stub then
    let sel := (s.drop stub.length).toString
    let has := fun (parts : Array String) => parts.any fun p => (sel.splitOn p).length > 1
    if #["launch", "setLaunchPath:", "setExecutableURL:", "openURL", "openApplication",
         "openFile", "executeAndReturnError", "executeAppleEvent"].any (sel.startsWith ·) then
      some "start"
    else if #["performSelector", "valueForKey", "setValue:forKey", "methodForSelector:",
              "instanceMethodForSelector:", "invoke", "loadAndReturnError:",
              "principalClass", "classNamed:"].any (sel.startsWith ·) || sel == "load" then
      some "lookup"
    else if has #["ContentsOfFile", "ContentsOfURL", "contentsAtPath"] then some "read"
    else if has #["contentsOfDirectoryAt", "enumeratorAt", "subpathsAtPath",
                  "subpathsOfDirectoryAtPath"] then some "list"
    else none
  else if startSymbols.contains s then some "start"
  else if lookupSymbols.contains s then some "lookup"
  else if readSymbols.contains s then some "read"
  else if listSymbols.contains s then some "list"
  else none

/-- The texts a string constant must not hold without a reason: what a lookup by name would be
given to start a process or load code. -/
def stringTokens : Array String := #[
  "NSTask", "NSUserScriptTask", "NSUserUnixTask", "NSAppleScript", "NSWorkspace",
  "posix_spawn", "execve", "execvp", "forkpty", "dlopen", "dlsym", "/bin/sh", "/bin/bash",
  "/bin/zsh", "/usr/bin/env", "osascript", "launchPath", "launchedTask", "executableURL",
  "launchAndReturnError"]

/-- A reason for a sensitive import or a flagged string of one object. -/
structure CEntry where
  /-- The object's file name (`ideil_spawn.o`). -/
  object : String
  /-- The imported symbol as `nm` prints it, or the flagged text. -/
  what : String
  /-- Why the object may. -/
  why : String

/-- What was read from one built object. -/
structure CObject where
  /-- The object's file name. -/
  name : String
  /-- The symbols it imports (`nm -u`). -/
  imports : Array String
  /-- The global symbols it defines (`nm -g -U`). -/
  defines : Array String
  /-- The `stringTokens` its string constants hold. -/
  strings : Array String
  /-- The number of supervisor-call instructions in its code. -/
  svcs : Nat

/-- The built objects. -/
structure Objects where
  /-- One per object, sorted by name. -/
  objs : Array CObject
  /-- Problems met while reading (a tool that failed, a source without a current object). -/
  unread : Array String

/-- The standard output of `cmd args`, or the failure. -/
def toolOutput (cmd : String) (args : Array String) : IO (Except String String) := do
  try
    let out ← IO.Process.output { cmd, args }
    if out.exitCode != 0 then
      return .error s!"{cmd} {" ".intercalate args.toList}: exit {out.exitCode}: {out.stderr}"
    return .ok out.stdout
  catch e => return .error s!"{cmd}: {e}"

/-- Reads one object file as `name`: its imports, definitions, flagged strings and
supervisor-call instructions (`nm`, `strings`, `otool`). -/
def readObject (file : System.FilePath) (name : String) : IO (Except String CObject) := do
  let lines := fun (s : String) => (s.splitOn "\n").toArray.filter (· != "")
  let .ok u ← toolOutput "/usr/bin/nm" #["-u", file.toString] | return .error s!"nm -u {file}"
  let .ok d ← toolOutput "/usr/bin/nm" #["-g", "-U", file.toString]
    | return .error s!"nm -g -U {file}"
  let .ok s ← toolOutput "/usr/bin/strings" #[file.toString] | return .error s!"strings {file}"
  let .ok t ← toolOutput "/usr/bin/otool" #["-tv", file.toString] | return .error s!"otool {file}"
  let defines := (lines d).filterMap fun l => (l.splitOn " ").getLast?
  let strings := stringTokens.filter fun tok => (s.splitOn tok).length > 1
  let svcs := ((lines t).filter fun l =>
    (l.splitOn "\t").any fun w => w == "svc" || w == "syscall" || w == "sysenter").size
  return .ok { name, imports := (lines u).qsort (· < ·), defines := defines.qsort (· < ·),
               strings, svcs }

/-- Reads every object built from `root/c`: a source without an object is a problem. Whether an
object is current is Lake's to say: the gates build every target before they run this. -/
def Objects.read (root : System.FilePath) : IO Objects := do
  let mut objs := #[]
  let mut problems := #[]
  let srcs := (← (root / "c").readDir).filter fun e =>
    e.fileName.endsWith ".c" || e.fileName.endsWith ".m"
  for e in srcs.qsort (·.fileName < ·.fileName) do
    if notBuilt.any (·.1 == e.fileName) then continue
    let name := (System.FilePath.mk e.fileName).withExtension "o" |>.toString
    let obj := root / ".lake" / "build" / "c" / name
    unless ← obj.pathExists do
      problems := problems.push s!"c/{e.fileName}: no built object {obj} (build every target first)"
      continue
    match ← readObject obj name with
    | .ok o => objs := objs.push o
    | .error err => problems := problems.push s!"c/{e.fileName}: {err}"
  return { objs, unread := problems }

/-- The record's lines for the objects: `object`, `U` or `D`, the symbol, tab-separated. -/
def Objects.record (o : Objects) : Array String :=
  o.objs.flatMap fun x =>
    x.imports.map (s!"{x.name}\tU\t{·}") ++ x.defines.map (s!"{x.name}\tD\t{·}")

/-- The header of the record file. -/
def recordHeader : String :=
  "# Released under Apache 2.0 license as described in the file LICENSE.\n\
   # Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)\n\
   # The symbols every object built from c/ imports (U) and defines (D), as `nm` prints them: the\n\
   # record the reach gate compares the built objects with (LeanTests/Reach/CObjects.lean). A new\n\
   # import or definition fails the gate until this file has it; `lake exe ideil-reach c-record`\n\
   # rewrites it from the built objects, and the change is read in review like code. Data, not\n\
   # Lean: one line per symbol, so two branches' additions merge.\n"

/-- The problems of the built objects against the record's `lines` and the lists: a symbol the
record lacks, a recorded symbol that is gone, a sensitive import or flagged string without a
reason, a reason that names nothing any more, a supervisor call. -/
def Objects.problems (o : Objects) (lines : Array String) (sites strs : Array CEntry) :
    Array String := Id.run do
  let mut out := o.unread
  let recorded : Std.HashSet String := lines.foldl (·.insert ·) {}
  let live := o.record
  let liveSet : Std.HashSet String := live.foldl (·.insert ·) {}
  for l in live do
    unless recorded.contains l do
      match l.splitOn "\t" with
      | [obj, "U", sym] =>
        out := out.push s!"c: {obj} imports {sym}, which {recordFile} does not record for it \
          (a new call out of the object: add it with `ideil-reach c-record` after reading it)"
      | [obj, _, sym] =>
        out := out.push s!"c: {obj} defines {sym}, which {recordFile} does not record for it"
      | _ => pure ()
  for l in lines do
    unless liveSet.contains l do
      out := out.push s!"c: {recordFile} records `{l.replace "\t" " "}`, which the built object \
        no longer has (remove the line)"
  for x in o.objs do
    for sym in x.imports do
      if let some cls := sensitive sym then
        unless sites.any fun e => e.object == x.name && e.what == sym do
          out := out.push s!"c: {x.name} imports {sym} ({cls}) and LeanTests/Reach/Allow.lean \
            gives no reason for it"
    for tok in x.strings do
      unless strs.any fun e => e.object == x.name && e.what == tok do
        out := out.push s!"c: {x.name} holds the text `{tok}` in a string constant and \
          LeanTests/Reach/Allow.lean gives no reason for it"
    if x.svcs > 0 then
      out := out.push s!"c: {x.name} holds {x.svcs} supervisor-call instruction(s): a system \
        call made without the C library"
  for e in sites do
    unless o.objs.any fun x => x.name == e.object && x.imports.contains e.what do
      out := out.push s!"c: LeanTests/Reach/Allow.lean gives a reason for {e.what} in \
        {e.object}, which does not import it (remove the entry)"
  for e in strs do
    unless o.objs.any fun x => x.name == e.object && x.strings.contains e.what do
      out := out.push s!"c: LeanTests/Reach/Allow.lean gives a reason for the text `{e.what}` \
        in {e.object}, which does not hold it (remove the entry)"
  return out

end LeanTests.Reach
