/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# What the manual's figures are drawn from

The figures of the manual are drawn from IDEiL's own structure, read when the figure's module is
elaborated, so that a picture cannot show something the code no longer has. Each term below turns
one source into a literal:

* `module_imports%` — the imports between IDEiL's modules (`Ideil`, `IdeilGui`, everything below
  them and the executables' roots), from the environment the manual is elaborated in, and for the
  modules the manual cannot import (those that define `main`) from their source headers; it fails
  when a module file of `Ideil/` or `IdeilGui/` has neither, so the graph is never partial;
* `layer_table%` — the layers, their allowed imports and the module rules of
  `scripts/layers.txt`, the table `scripts/layer-check.sh` enforces;
* `spawn_sites%` — every declaration that starts a process without a permit, with its kind and
  reason, from the `start` class of the reach gate's lists (`LeanTests/Reach/Allow.lean`), the
  gate that fails on an unnamed start;
* `callers_of% f g …` — the declarations of IDEiL's modules whose definitions use `f`, `g`, …
  directly (the starts behind a permit: the callers of `Ideil.Rt.Permit.spawn` and `run`);
* `shot_targets% "name"` — the named targets of a scripted screenshot
  (`manual/static/shots/<name>.targets.txt`, written beside the shot by `scripts/docs-shots.sh`);
* `ctor_names% T` — every constructor of the inductive type `T` with its doc string;
* `ctor_samples% T` — every constructor of the inductive type `T`, in declaration order, with its
  doc string and a value built with `default` for each field.

Lake tracks a module's source and imports only, so `scripts/docs-build.sh` elaborates the figure
modules again when one of the files these terms read changes (its `checks_stamp`).
-/

namespace IdeilManual.Figures.Data

open Lean Elab Term Meta

/-- The repository's root seen from where the manual is elaborated (`manual/`, or the
repository itself). -/
def repoRoot : IO System.FilePath := do
  if ← System.FilePath.pathExists "../scripts/layers.txt" then return ".."
  if ← System.FilePath.pathExists "scripts/layers.txt" then return "."
  throw <| IO.userError "the repository's scripts/layers.txt is not found from here"

/-- The modules of IDEiL among `names`: `Ideil`, `IdeilGui` and the modules below them. -/
def ownModule (n : Name) : Bool :=
  [`Ideil, `IdeilGui].any (·.isPrefixOf n) || [`Main, `ProductMain, `EngineMain].contains n

/-- The Lean files below `dir`, as module names below `pfx`. -/
partial def moduleFiles (dir : System.FilePath) (pfx : Name) : IO (Array Name) := do
  let mut out := #[]
  for e in ← dir.readDir do
    if ← e.path.isDir then out := out ++ (← moduleFiles e.path (pfx.str e.fileName))
    else if e.fileName.endsWith ".lean" then
      out := out.push (pfx.str (e.fileName.dropEnd 5).toString)
  return out

/-- The modules a Lean file imports, read from its header: the `import` lines (with `public`,
`meta` or `private` before them) before the module's code starts. -/
def headerImports (text : String) : Array String := Id.run do
  let mut out := #[]
  let mut inComment := false
  for raw in text.splitOn "\n" do
    let l := raw.trimAscii.toString
    if inComment then
      if (l.splitOn "-/").length > 1 then inComment := false
      continue
    if l.startsWith "/-!" then break
    if l.startsWith "/-" then
      if (l.splitOn "-/").length == 1 then inComment := true
      continue
    if l.isEmpty || l.startsWith "--" || l == "module" then continue
    let ws := (l.splitOn " ").filter (!·.isEmpty)
    let ws := ws.dropWhile (["public", "meta", "private"].contains ·)
    match ws with
    | "import" :: m :: _ => out := out.push m
    | _ => break
  return out

/-- The roots of IDEiL's executables, which no library imports (each defines `main`). -/
def rootModules : List Name := [`Main, `ProductMain, `EngineMain]

/-- `module_imports%`: `Array (String × Array String)`, each of IDEiL's modules with the modules
of IDEiL it imports, sorted by name. -/
syntax (name := moduleImports) "module_imports%" : term

/-- The elaborator of `module_imports%` (see the module docstring). -/
@[term_elab moduleImports]
def elabModuleImports : TermElab := fun _ expected? => do
  let env ← getEnv
  let names := env.header.moduleNames
  let mut rows : Array (String × Array String) := #[]
  for i in [0:names.size] do
    let n := names[i]!
    unless ownModule n do continue
    let imps := (env.header.moduleData[i]!.imports.map (·.module)).filter ownModule
    rows := rows.push (n.toString, (imps.map (·.toString)).qsort (· < ·))
  rows := rows.qsort (·.1 < ·.1)
  let root ← repoRoot
  let mut onDisk := #[]
  for (d, p) in [("Ideil", `Ideil), ("IdeilGui", `IdeilGui)] do
    onDisk := onDisk ++ (← moduleFiles (root / d) p)
  -- the modules the manual cannot import (each defines `main`): their imports from their headers
  for m in onDisk ++ rootModules.toArray do
    if rows.any (·.1 == m.toString) then continue
    let file := root / System.FilePath.mk ((m.toString.replace "." "/") ++ ".lean")
    unless ← file.pathExists do continue
    let imps := (headerImports (← IO.FS.readFile file)).filter (ownModule ·.toName)
    rows := rows.push (m.toString, imps.qsort (· < ·))
  rows := rows.qsort (·.1 < ·.1)
  let missing := onDisk.filter fun m => !rows.any (·.1 == m.toString)
  unless missing.isEmpty do
    throwError "module_imports%: no imports found for {missing.size} of IDEiL's modules \
      ({missing.toList.take 5}…)"
  let stx ← rows.mapM fun (m, is) => `(($(quote m), $(quote is)))
  elabTerm (← `((#[$stx,*] : Array (String × Array String)))) expected?

/-- The layer table of `scripts/layers.txt`: the layers bottom first with the layers each may
import, the module rules (pattern, layer) and the accepted upward imports (from, to). -/
structure LayerTable where
  /-- The layers, bottom first, each with the layers it lists. -/
  layers : Array (String × Array String)
  /-- The `module <pattern> <Layer>` rows. -/
  rules : Array (String × String)
  /-- The `allow <module> -> <module>` rows. -/
  allows : Array (String × String)
deriving Inhabited, Repr

/-- The rows of a layer table's text (comments dropped). -/
def parseLayers (text : String) : LayerTable := Id.run do
  let mut t : LayerTable := { layers := #[], rules := #[], allows := #[] }
  for raw in text.splitOn "\n" do
    let line := ((raw.splitOn "#").headD "").trimAscii.toString
    let ws := (line.split Char.isWhitespace).toList.map (·.toString) |>.filter (!·.isEmpty)
    match ws with
    | "layer" :: name :: ":" :: lows => t := { t with layers := t.layers.push (name, lows.toArray) }
    | "module" :: pat :: layer :: _ => t := { t with rules := t.rules.push (pat, layer) }
    | "allow" :: a :: "->" :: b :: _ => t := { t with allows := t.allows.push (a, b) }
    | _ => pure ()
  return t

/-- `layer_table%`: the `LayerTable` of `scripts/layers.txt`. -/
syntax (name := layerTable) "layer_table%" : term

/-- The elaborator of `layer_table%`. -/
@[term_elab layerTable]
def elabLayerTable : TermElab := fun _ expected? => do
  let t := parseLayers (← IO.FS.readFile ((← repoRoot) / "scripts" / "layers.txt"))
  if t.layers.isEmpty then throwError "layer_table%: scripts/layers.txt has no layer rows"
  let ls ← t.layers.mapM fun (n, lo) => `(($(quote n), $(quote lo)))
  let rs ← t.rules.mapM fun (p, l) => `(($(quote p), $(quote l)))
  let as ← t.allows.mapM fun (a, b) => `(($(quote a), $(quote b)))
  elabTerm (← `(IdeilManual.Figures.Data.LayerTable.mk #[$ls,*] #[$rs,*] #[$as,*])) expected?

/-- The string literals of a line of Python, in order (`"…"` only, with `\"` escapes). -/
def stringLiterals (s : String) : Array String := Id.run do
  let mut out := #[]
  let mut cur : Option String := none
  let mut esc := false
  for c in s.toList do
    match cur with
    | none => if c == '"' then cur := some ""
    | some acc =>
      if esc then cur := some (acc.push c); esc := false
      else if c == '\\' then esc := true
      else if c == '"' then out := out.push acc; cur := none
      else cur := some (acc.push c)
  return out

/-- The file that holds the reach gate's lists. -/
def sitesFile : System.FilePath := "LeanTests" / "Reach" / "Allow.lean"

/-- The text of the `start` class's list in `sitesFile`: from the class's name to the next
class. -/
def startSection (text : String) : String :=
  (((text.splitOn "{ name := \"start\"")[1]?.getD "").splitOn "{ name := \"").headD ""

/-- The entries of the `start` class of the reach gate's lists that the picture draws:
(`file:declaration`, kind, reason) for the kinds `primitive`, `own` and `user`, and the number of
entries of every kind. An entry is `⟨`Module, `Declaration, .kind, "reason"⟩`, over one line or
more; its file is the module's and its declaration the name's last part. -/
def parseSites (text : String) : Array (String × String × String) × Nat := Id.run do
  let chunks := ((startSection text).splitOn "⟨`").drop 1
  let mut out := #[]
  for c in chunks do
    let entry := (c.splitOn "⟩").headD ""
    let [m, d, k] := ((entry.splitOn ",").take 3).map (·.trimAscii.toString) | continue
    let some why := (stringLiterals entry)[0]? | continue
    let file := "/".intercalate (m.splitOn ".") ++ ".lean"
    let decl := ((d.drop 1).toString.splitOn ".").getLast?.getD d
    let kind := (k.drop 1).toString
    if kind == "primitive" || kind == "own" || kind == "user" then
      out := out.push (s!"{file}:{decl}", kind, why)
  return (out, chunks.length)

/-- `spawn_sites%`: `Array (String × String × String)`, the declarations the reach gate's lists
name as starting a process without a permit (the kinds `primitive`, `own` and `user` of the class
`start` in `LeanTests/Reach/Allow.lean`), in their order. -/
syntax (name := spawnSites) "spawn_sites%" : term

/-- The elaborator of `spawn_sites%`. -/
@[term_elab spawnSites]
def elabSpawnSites : TermElab := fun _ expected? => do
  let text ← IO.FS.readFile ((← repoRoot) / sitesFile)
  let (sites, entries) := parseSites text
  let closed := ((startSection text).splitOn "\"⟩").length - 1
  if sites.isEmpty || entries != closed then
    throwError "spawn_sites%: read {entries} entries and {closed} closing brackets in the start \
      class of {sitesFile}; each entry is ⟨`Module, `Declaration, .kind, \"why\"⟩"
  let stx ← sites.mapM fun (k, kind, why) => `(($(quote k), $(quote kind), $(quote why)))
  elabTerm (← `((#[$stx,*] : Array (String × String × String)))) expected?

/-- `callers_of% f g …`: `Array String`, the declarations of IDEiL's modules (no internal names)
whose definitions use one of the constants `f`, `g`, … directly, sorted. -/
syntax (name := callersOf) "callers_of% " ident+ : term

/-- The elaborator of `callers_of%`. -/
@[term_elab callersOf]
def elabCallersOf : TermElab := fun stx expected? => do
  let `(callers_of% $fs:ident*) := stx | throwUnsupportedSyntax
  let targets ← fs.mapM fun f => realizeGlobalConstNoOverloadWithInfo f
  let env ← getEnv
  let mut out : Array String := #[]
  for (n, info) in env.constants.toList do
    if n.isInternal || targets.contains n then continue
    let some i := env.getModuleIdxFor? n | continue
    unless ownModule env.header.moduleNames[i.toNat]! do continue
    let some v := info.value? | continue
    if targets.any v.getUsedConstants.contains then out := out.push n.toString
  if out.isEmpty then throwError "callers_of%: nothing uses {targets}"
  elabTerm (← `(($(quote (out.qsort (· < ·))) : Array String))) expected?

/-- A shot's named targets: the picture's size in points and each target's rectangle. -/
structure ShotTargets where
  /-- The shot's name (`window-dark`). -/
  name : String
  /-- Its width in points. -/
  width : Nat
  /-- Its height in points. -/
  height : Nat
  /-- The named targets: name, x, y, width, height (points). -/
  targets : Array (String × Nat × Nat × Nat × Nat)
deriving Inhabited, Repr

/-- The targets file's text, read: the `#window` line and the target lines. -/
def parseTargets (name text : String) : Except String ShotTargets := do
  let lines := (text.splitOn "\n").filter (!·.trimAscii.isEmpty)
  let nat (s : String) : Except String Nat :=
    match s.toNat? with | some n => .ok n | none => .error s!"{name}: {s} is not a number"
  let mut t : ShotTargets := { name, width := 0, height := 0, targets := #[] }
  for l in lines do
    match (l.splitOn " ").filter (!·.isEmpty) with
    | ["#window", w, h] => t := { t with width := ← nat w, height := ← nat h }
    | [n, x, y, w, h] =>
      unless n.startsWith "#" do
        t := { t with targets := t.targets.push (n, ← nat x, ← nat y, ← nat w, ← nat h) }
    | _ => pure ()
  if t.width == 0 then throw s!"{name}: the targets file has no #window line"
  return t

/-- `shot_targets% "name"`: the `ShotTargets` of `manual/static/shots/<name>.targets.txt`. -/
syntax (name := shotTargets) "shot_targets% " str : term

/-- The elaborator of `shot_targets%`. -/
@[term_elab shotTargets]
def elabShotTargets : TermElab := fun stx expected? => do
  let `(shot_targets% $s:str) := stx | throwUnsupportedSyntax
  let name := s.getString
  let file := (← repoRoot) / "manual" / "static" / "shots" / s!"{name}.targets.txt"
  unless ← file.pathExists do
    throwErrorAt s "no {file}: run bash scripts/docs-shots.sh (it writes the targets beside \
      each shot)"
  match parseTargets name (← IO.FS.readFile file) with
  | .error e => throwErrorAt s e
  | .ok t =>
    let ts ← t.targets.mapM fun (n, x, y, w, h) =>
      `(($(quote n), $(quote x), $(quote y), $(quote w), $(quote h)))
    let v ← `(IdeilManual.Figures.Data.ShotTargets.mk $(quote name) $(quote t.width)
      $(quote t.height) #[$ts,*])
    elabTerm v expected?

/-- `ctor_samples% T`: `Array (String × String × T)`, each constructor of the inductive type `T`
in declaration order: its name (the last component), its doc string, and the constructor applied
to `default` for each field. -/
syntax (name := ctorSamples) "ctor_samples% " ident : term

/-- The elaborator of `ctor_samples%`. -/
@[term_elab ctorSamples]
def elabCtorSamples : TermElab := fun stx expected? => do
  let `(ctor_samples% $t:ident) := stx | throwUnsupportedSyntax
  let n ← realizeGlobalConstNoOverloadWithInfo t
  let env ← getEnv
  let some (.inductInfo iv) := env.find? n | throwErrorAt t "{n} is not an inductive type"
  let mut items := #[]
  for c in iv.ctors do
    let some (.ctorInfo ci) := env.find? c | throwError "{c} is not a constructor"
    let doc := ((← findDocString? env c).getD "").trimAscii.toString
    let args ← (List.replicate ci.numFields ()).toArray.mapM fun _ => `(default)
    let v ← if args.isEmpty then `($(mkCIdent c)) else `($(mkCIdent c) $args*)
    let name := match c with | .str _ s => s | _ => c.toString
    items := items.push (← `(($(quote name), $(quote doc), $v)))
  elabTerm (← `((#[$items,*] : Array (String × String × $(mkCIdent n))))) expected?

/-- `ctor_names% T`: `Array (String × String)`, each constructor of the inductive type `T` in
declaration order with its doc string. -/
syntax (name := ctorNames) "ctor_names% " ident : term

/-- The elaborator of `ctor_names%`. -/
@[term_elab ctorNames]
def elabCtorNames : TermElab := fun stx expected? => do
  let `(ctor_names% $t:ident) := stx | throwUnsupportedSyntax
  let n ← realizeGlobalConstNoOverloadWithInfo t
  let env ← getEnv
  let some (.inductInfo iv) := env.find? n | throwErrorAt t "{n} is not an inductive type"
  let items ← iv.ctors.toArray.mapM fun c => do
    let doc := ((← findDocString? env c).getD "").trimAscii.toString
    let name := match c with | .str _ s => s | _ => c.toString
    `(($(quote name), $(quote doc)))
  elabTerm (← `((#[$items,*] : Array (String × String)))) expected?

end IdeilManual.Figures.Data
