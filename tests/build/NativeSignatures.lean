/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Lean

/-!
# Native signatures

Run with the pinned Lean after the reach targets build. Only read generated C for modules
with source bindings. Compile the product and test implementations separately with a forced
header. Check the exported names as well because a prototype does not require a definition.
-/

open System

/-- Collect the declarations of IDEiL imports from the module that binds each one. -/
private def declarations (ir : FilePath) : IO (Array (String × String)) := do
  let files ← IO.Process.run { cmd := "git", args := #["grep", "-l", "-F",
    "extern \"ideil_", "--", ":(top,glob)*.lean", "Ideil/*.lean",
    "IdeilGui/*.lean", "LeanTests/*.lean"] }
  let mut result := #[]
  for file in files.splitOn "\n" do
    -- The strings in Plants describe synthetic modules for the reach tests.
    if file.isEmpty || file == "LeanTests/Reach/Plants.lean" then continue
    let source ← IO.FS.readFile file
    let lines := (← IO.FS.readFile (ir / (FilePath.mk file).withExtension "c")).splitOn "\n"
    let prototypes := lines.filter fun line =>
      (line.startsWith "lean_object* ideil_" || line.startsWith "size_t ideil_") &&
        line.endsWith ");"
    for binding in (source.splitOn "extern \"ideil_").drop 1 do
      let name := "ideil_" ++ (binding.takeWhile (· != '"')).toString
      let [decl] := prototypes.filter (·.contains s!" {name}(")
        | throw <| IO.userError s!"{file}: expected one generated declaration for {name}"
      -- An empty parameter list permits extra arguments in older C dialects.
      result := result.push (name, decl.replace "();" "(void);")
  if result.isEmpty then throw <| IO.userError "no native bindings"
  return result

/-- Compile one native file and return its external definitions or the compiler diagnostics. -/
private def compile (dir src : FilePath) (flags : Array String) :
    IO (Except String (List String)) := do
  let obj := (dir / "wrapper.o").toString
  let args := #["-O2", "-fPIC", "-Werror", "-I", ((← IO.appDir) / ".." / "include").toString,
    "-I", "c", "-include", (dir / "imports.h").toString, "-c", src.toString, "-o", obj] ++ flags
  let out ← IO.Process.output { cmd := "cc", args }
  if out.exitCode != 0 then return .error out.stderr
  let names ← IO.Process.run { cmd := "nm", args := #["-gjU", obj] }
  return .ok ((names.splitOn "\n").map fun s => (s.dropPrefix "_").toString)

/-- Check type errors by diagnostic and a removed definition by its missing object symbol. -/
private def mutations (dir : FilePath) (file text : String) (flags : Array String) : IO Unit := do
  let cases := #[
    ("ideil_sys.c", "ideil_sys_pipe", "(void)", "(lean_obj_arg w)"),
    ("ideil_sys.c", "ideil_sys_lseek", "(uint64_t fd, uint64_t", "(uint64_t fd, int64_t"),
    ("ideil_sys.c", "ideil_sys_pipe", "(void)", ""),
    ("ideil_gui_nohooks.c", "ideil_gui_webview_query", "(uint32_t", "(uint64_t")]
  for (path, name, before, after) in cases do
    if file != path then continue
    let src := dir / file
    let replacement := if after.isEmpty then "missing" ++ name ++ before else name ++ after
    IO.FS.writeFile src (text.replace (name ++ before) replacement)
    match ← compile dir src flags with
    | .error msg =>
      unless !after.isEmpty && msg.contains s!"conflicting types for '{name}'" do
        throw <| IO.userError msg
    | .ok names =>
      unless after.isEmpty && !names.contains name do
        throw <| IO.userError s!"missed change to {name} in {file}"

/-- Compare generated prototypes with each implementation in the Lake object tables. -/
private def check (dir build : FilePath) : IO Unit := do
  let imports ← declarations (build / "ir")
  let names := imports.map Prod.fst
  IO.FS.writeFile (dir / "imports.h") ("#include <lean/lean.h>\n" ++
    String.intercalate "\n" (imports.toList.map Prod.snd) ++ "\n")
  let mut group := ""
  let mut found := #[]
  let mut tested := 0
  for row in (← IO.FS.readFile "lakefile.lean").splitOn "\n" do
    if row.startsWith "c_objects " then group := (row.drop 10).toString
    unless row.startsWith "  | " && row.contains "_o \"" do continue
    let some (file : String) := (row.splitOn "\"")[1]? | throw <| IO.userError row
    let src := FilePath.mk "c" / file
    let text ← IO.FS.readFile src
    if !text.contains "LEAN_EXPORT " || file == "ideil_engine_entry.c" then continue
    let flags ← match group with
      | "leanInc" => pure #[]
      | "leanDepr" => pure #["-Wno-deprecated-declarations"]
      | "objcLean" => pure #["-fobjc-arc"]
      | "objcDeprLean" => pure #["-fobjc-arc", "-Wno-deprecated-declarations"]
      | _ => throw <| IO.userError s!"unknown flags for {file}: {group}"
    let symbols ← IO.ofExcept (← compile dir src flags)
    let obj := build / "c" / (FilePath.mk file).withExtension "o"
    let built ← IO.Process.run { cmd := "nm", args := #["-gjU", obj.toString] }
    for name in symbols do
      if names.contains name then
        unless (built.splitOn "\n").contains ("_" ++ name) do
          throw <| IO.userError s!"missing {name} in {obj}"
        found := found.push name
    mutations dir file text flags
    if file == "ideil_sys.c" || file == "ideil_gui_nohooks.c" then tested := tested + 1
  unless tested == 2 do throw <| IO.userError "missing mutation inputs"
  for name in names do
    let expected := if #["ideil_gui_webview_query", "ideil_gui_webview_flood"].contains name
      then 2 else 1
    unless found.count name == expected do
      throw <| IO.userError s!"expected {expected} definitions of {name}, got {found.count name}"
  IO.println s!"Native signatures: {names.size} imports, {found.size} definitions"

/-- Check the native objects and generated C in the build directory. -/
def main (args : List String) : IO Unit :=
  IO.FS.withTempDir fun dir => check dir (args.headD ".lake/build")
