/-!
# Blueprint state (round 4 B1)

The pure half of the blueprint build / serve feature: what the reducer asks the bridge
(`BlueprintOp`, through `Cmd.blueprint`), what the bridge reports (`BlueprintUpdate`, through
`EngineUpdate.blueprint`, mirrored by `EngineBridge.poll`) and what the state keeps
(`State.blueprint`). The commands are in `Ideil/UI/RunBlueprint.lean`; the processes in
`Ideil/Project/Build.lean` (`BuildKind.blueprint`, `.blueprintServe`, `Run.cancel`).
No imports: `State.lean` names these types.
-/

namespace Ideil.UI

/-- What `Cmd.blueprint` asks the bridge (`Hooks.onBlueprint`): `lake exe vbp build` (in the
build slot, single-flight with `lake build`), the same with `--serve` (its own slot), stop the
server, cancel the build in the build slot (either kind). -/
inductive BlueprintOp | build | serve | stop | cancelBuild
  deriving Repr, BEq, Inhabited

/-- A partial update from the bridge; `none` fields are left unchanged. -/
structure BlueprintUpdate where
  /-- The workspace builds a blueprint (`Workspace.blueprint?`; detected once per root). -/
  detected? : Option Bool := none
  /-- The preview server's URL (`some none`: none any more). -/
  url? : Option (Option String) := none
  serving? : Option Bool := none
  /-- A blueprint build (or a serve that has not printed its URL yet) is running. -/
  building? : Option Bool := none
  /-- The last blueprint run's exit code (`some none`: running). -/
  exit? : Option (Option UInt32) := none
  /-- `outDir/index.html` exists (checked on detection and when a build finishes). -/
  outExists? : Option Bool := none
  /-- Where the site is written (`BlueprintInfo.outDir`). -/
  outDir? : Option String := none
  deriving Repr, BEq, Inhabited

structure BlueprintState where
  detected : Bool := false
  url? : Option String := none
  serving : Bool := false
  building : Bool := false
  lastExit? : Option UInt32 := none
  outExists : Bool := false
  outDir : String := ""
  /-- `(openTab, openWeb)` once the serve's URL arrives (`Blueprint: Open in Browser` while not
  serving starts the server and opens the page then; B2/B3 use the flags for the reader tab and
  the web window). -/
  pendingOpen : Option (Bool × Bool) := none
  deriving Repr, BEq, Inhabited

namespace BlueprintState

def apply (b : BlueprintState) (u : BlueprintUpdate) : BlueprintState :=
  { b with
    detected := u.detected?.getD b.detected
    url? := u.url?.getD b.url?
    serving := u.serving?.getD b.serving
    building := u.building?.getD b.building
    lastExit? := u.exit?.getD b.lastExit?
    outExists := u.outExists?.getD b.outExists
    outDir := u.outDir?.getD b.outDir }

/-- `8123` of `http://127.0.0.1:8123/`. -/
def port? (b : BlueprintState) : Option String := do
  let url ← b.url?
  let afterScheme := (url.splitOn "://").getD 1 ""
  let host := (afterScheme.splitOn "/").headD ""
  let ps := host.splitOn ":"
  guard (ps.length ≥ 2)
  let p := ps.getLast!
  guard (!p.isEmpty)
  return p

/-- The status item: `§ blueprint`, `§ blueprint :8123` while serving (GUI / chrome bar), or
`blueprint` / `blueprint :8123` (the plain bar's ` | blueprint`). Empty when no blueprint was
detected and nothing runs. -/
def statusWord (b : BlueprintState) : String :=
  if !b.detected && !b.serving && !b.building then "" else
  match b.serving, b.port? with
  | true, some p => s!"blueprint :{p}"
  | true, none => "blueprint …"  -- a server still building
  | _, _ => if b.building then "blueprint …" else "blueprint"

def statusItem (b : BlueprintState) : String :=
  let w := b.statusWord
  if w.isEmpty then "" else "§ " ++ w

end BlueprintState

end Ideil.UI
