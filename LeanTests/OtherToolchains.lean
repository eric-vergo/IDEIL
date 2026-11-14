/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.External.Nav
import Ideil.Project.Engines
import Ideil.UI.EngineBridge.Poll
import Ideil.UI.RunInfoview
import Ideil.UI.RunDiff
import LeanTests.Support.Check
import LeanTests.R6B3Client

/-!
# Projects on other toolchains: messages, elan's toolchain, a server that misbehaves

The quick checks (`run`, in `ideil-engine-test`, also `--external`):

* the messages (`Ideil.Engine.External.Limits`) name the project's toolchain, say what works and
  what needs a project on Lean 4.35.0 or lean-beam; the status bar's tag names the route; the
  refusals the bridge hands the UI core are the ones the UI core asks for (the audit, the hover in
  the goals);
* elan's toolchain for a Lake project without `lean-toolchain`
  (`Ideil.Project.ElanToolchain`): the settings file, channels, elan's order (`ELAN_TOOLCHAIN`, an
  override, a `lean-toolchain` above, the default), and three scratch elan homes: the default is
  IDEiL's version, another installed version, or none;
* against a fake server: a request during which the server's worker crashes switches its feature
  off until the engine restarts, with one note and no engine error; a request the server never
  answers ends at its deadline; a server that exits on a request leaves the next requests
  answering at once and says it exited.

`ideil-engine-test --toolchain-crash FILE L:C` (`crashProbe`): code actions that may crash an old
server's worker (Lean 4.8.0), on a real server. `ideil-engine-test --toolchain-route DIR` (`probe`):
for the Lake project at `DIR`, prints
`route <name>`, `toolchain <spec>`, `origin <file|elan …|unresolved …>`, `lake <path>` (the build
commands' `lake`), `problem <text>` or `problem none`, and `refusal <text>` or `refusal none`
(the bridge's: no engine starts). The engine suite's lane `elandefault` runs it under scratch elan
homes.
-/

namespace LeanTests.OtherToolchains

open Lean Ideil.Engine LeanTests.Support
open Ideil.Engine.External
open Ideil.Project

/-- Whether `s` contains `t`. -/
def has (s t : String) : Bool := (s.splitOn t).length > 1

/-! ## Messages -/

/-- The wording of `Limits`: each message names the toolchain. -/
def messages (check : Check) : IO Unit := do
  let own := Limits.needsOwnEngine "Verify" "v4.34.1"
  check "limits: a feature of IDEiL's own engine names both versions"
    (has own "Lean 4.35.0" && has own "Lean v4.34.1" && own.startsWith "Verify needs") own
  let own0 := Limits.needsOwnEngine "Verify"
  check "limits: on IDEiL's own toolchain it names the engines" (has own0 "supervised or embedded")
    own0
  let beam := Limits.needsBeam "The scratchpad" "v4.8.0"
  check "limits: a feature of lean-beam names 4.36, 4.35.0 and the project's version"
    (has beam "lean-beam" && has beam "4.36" && has beam "4.35.0" && has beam "Lean v4.8.0") beam
  let lacks := Limits.serverLacks "Rename" "v4.3.0" "lean --server" "textDocument/rename"
  check "limits: a request the server lacks names the version and the request"
    (lacks == "Rename is not available on Lean v4.3.0: its server does not answer \
      textDocument/rename") lacks
  let crash := Limits.crashedOn "Code actions" "v4.8.0" "lean --server"
  check "limits: a request that crashed the worker is off until the engine restarts"
    (has crash "until the engine restarts" && has crash "Lean v4.8.0 worker") crash
  check "limits: the status tag names the route and the toolchain"
    (Limits.routeTag "plain" "v4.34.1" == " [v4.34.1 · Lean server]" &&
     Limits.routeTag "beam" "v4.36.0-rc2" == " [v4.36.0-rc2 · lean-beam]" &&
     Limits.routeTag "missing" "v4.99.0" == " [v4.99.0 not installed]" &&
     Limits.routeTag "own" "" == "") ""
  check "limits: the kernel and check items name the toolchain, or say external"
    (Limits.kernelLabel "v4.34.1" == "kernel: cpp (Lean v4.34.1)" &&
     Limits.checkLabel "v4.34.1" == "check: n/a (Lean v4.34.1)" &&
     Limits.kernelLabel "" == "kernel: cpp (external)" &&
     Limits.checkLabel "" == "check: n/a (external)") ""
  let plain := (Limits.banner "plain" "v4.34.1").getD ""
  check "limits: the plain route's banner: the version, what needs 4.35.0 and lean-beam"
    (plain.startsWith "Lean v4.34.1 project, on its own Lean server. " && has plain "Verify" &&
     has plain "4.35.0" &&
     has plain "lean-beam") plain
  let beamB := (Limits.banner "beam" "v4.36.0-rc2" "elan's default").getD ""
  check "limits: the Beam route's banner says where the toolchain came from"
    (beamB.startsWith "Lean v4.36.0-rc2 project (no lean-toolchain: elan's default), " &&
     has beamB "lean-beam" && !has beamB "scratchpad") beamB
  check "limits: no banner on IDEiL's own toolchain or a missing one"
    ((Limits.banner "own" "").isNone && (Limits.banner "missing" "v4.99.0").isNone) ""
  -- the keys the UI core reads (`State.engineRefusal?`) are among the refusals the bridge sends
  let rs := Ideil.UI.EngineBridge.refusalsFor .external "v4.34.1"
  let key (f : String) := (rs.find? (·.1 == f)).map (·.2)
  check "limits: the bridge hands the UI core the audit's and the goal hover's refusals"
    ((key "Comparator: Audit").any (has · "Lean v4.34.1") &&
     (key "Hover in the goals").any (has · "4.35.0") &&
     (Ideil.UI.EngineBridge.refusalsFor .supervised "").isEmpty) s!"{rs}"
  -- the UI core shows them
  let s0 : Ideil.UI.State :=
    Ideil.UI.State.ofDoc { buf := Ideil.Core.Buffer.ofString "", doc := { path := "/p/A.lean" } }
  let s1 := { s0 with engineLabel := "external ✓", engineRefusals := rs }
  let (s2, _) := Ideil.UI.RunInfoview.hoverCmd s1
  check "limits: the infoview's hover says what it needs, with the toolchain"
    (s2.message == (key "Hover in the goals").getD "-") s2.message
  check "limits: the audit's refusal" (s1.auditUnavailable? == key "Comparator: Audit") ""

/-! ## elan's toolchain -/

/-- Equality of elan's picks, for the checks. -/
instance : BEq ElanToolchain.Pick where
  beq
    | .ok a, .ok b => a == b
    | .error a, .error b => a == b
    | _, _ => false

/-- The installed toolchain folders of the pure checks. -/
def installed : Array String :=
  #["leanprover--lean4---v4.8.0", "leanprover--lean4---v4.35.0", "leanprover--lean4---v4.34.1",
    "leanprover--lean4---v4.36.0-rc2", "leanprover--lean4-nightly---nightly-2025-01-02",
    "leanprover--lean4-nightly---nightly-2025-03-01"]

/-- `pickFor` with the settings `s`, `env?`, and `lean-toolchain` files at the folders `files`. -/
def pick (dir : System.FilePath) (s : ElanToolchain.ElanSettings) (env? : Option String := none)
    (files : List (String × String) := []) : IO ElanToolchain.Pick :=
  ElanToolchain.pickFor dir s installed env? fun d => pure ((files.lookup d.toString).map .ok)

/-- Reading elan's settings, channels and elan's order, without a file system. -/
def elanPure (check : Check) : IO Unit := do
  let s := ElanToolchain.parseSettings
    "default_toolchain = \"leanprover/lean4:stable\"\ntelemetry = false\nversion = \"12\"\n\n\
     [overrides]\n\"/w/over\" = \"v4.8.0\"\n"
  check "elan: the settings' default and overrides"
    (s.default? == some "leanprover/lean4:stable" && s.overrides == #[("/w/over", "v4.8.0")])
    s!"{repr s}"
  check "elan: a name without an origin is leanprover/lean4's"
    (ElanToolchain.normalise "v4.8.0" == "leanprover/lean4:v4.8.0" &&
     ElanToolchain.normalise "leanprover/lean4:v4.8.0" == "leanprover/lean4:v4.8.0") ""
  let rc (c : String) := ElanToolchain.resolveChannel (ElanToolchain.normalise c) installed
  check "elan: stable is the newest installed release, beta may be a candidate, nightly the newest"
    (rc "stable" == some "leanprover/lean4:v4.35.0" &&
     rc "beta" == some "leanprover/lean4:v4.36.0-rc2" &&
     rc "nightly" == some "leanprover/lean4-nightly:nightly-2025-03-01" &&
     rc "v4.8.0" == some "leanprover/lean4:v4.8.0" &&
     ElanToolchain.resolveChannel "leanprover/lean4:stable" #[] == none)
    s!"{rc "stable"} {rc "beta"} {rc "nightly"}"
  let dflt : ElanToolchain.ElanSettings := { default? := some "leanprover/lean4:v4.34.1" }
  check "elan: the default"
    ((← pick "/w/p" dflt) == .ok ("leanprover/lean4:v4.34.1", "elan's default")) ""
  check "elan: ELAN_TOOLCHAIN comes first"
    ((← pick "/w/p" dflt (some "v4.8.0")) == .ok ("leanprover/lean4:v4.8.0", "ELAN_TOOLCHAIN")) ""
  let over := { dflt with overrides := #[("/w", "leanprover/lean4:v4.8.0")] }
  check "elan: an override of a folder above comes before the default"
    ((← pick "/w/p" over) == .ok ("leanprover/lean4:v4.8.0", "elan's override for /w")) ""
  check "elan: a lean-toolchain above comes before an override further up"
    ((← pick "/w/p/q" over (files := [("/w/p", "leanprover/lean4:v4.36.0-rc2\n")])) ==
      .ok ("leanprover/lean4:v4.36.0-rc2", "the lean-toolchain of /w/p")) ""
  check "elan: no default"
    ((← pick "/w/p" {}) == .error "elan has no default toolchain") ""
  let st : ElanToolchain.ElanSettings := { default? := some "stable" }
  check "elan: a channel with nothing installed is reported"
    (match ← ElanToolchain.pickFor "/w" st #[] none (fun _ => pure none) with
     | .error e => has e "`stable`"
     | .ok _ => false) ""

/-- A scratch elan home under `dir` whose `settings.toml` names `default?` and whose
`toolchains/` holds a folder for each of `tcs` (empty: nothing is run from them here). -/
def scratchHome (dir : System.FilePath) (default? : Option String) (tcs : Array String) :
    IO System.FilePath := do
  let home := dir / "elan"
  IO.FS.createDirAll (home / "toolchains")
  for t in tcs do IO.FS.createDirAll (home / "toolchains" / Ideil.Rt.elanDirName t)
  let d := match default? with
    | some t => s!"default_toolchain = \"{t}\"\n"
    | none => ""
  IO.FS.writeFile (home / "settings.toml") s!"{d}version = \"12\"\n\n[overrides]\n"
  return home

/-- The three cases of a project without `lean-toolchain`, with scratch elan homes: the default
is IDEiL's version, another installed version, or none; and the route each gives. -/
def elanHomes (check : Check) : IO Unit := do
  let dir ← Ideil.Rt.IO.createTempDir
  try
    let proj := dir / "p"
    IO.FS.createDirAll proj
    IO.FS.writeFile (proj / "lakefile.toml") "name = \"p\"\n"
    let own := Ideil.Project.ideilToolchain
    let other := "leanprover/lean4:v4.34.1"
    let h1 ← scratchHome (dir / "a") (some "leanprover/lean4:stable")
      #[own, "leanprover/lean4:v4.36.0-rc2"]
    let h2 ← scratchHome (dir / "b") (some other) #[own, other]
    let h3 ← scratchHome (dir / "c") none #[own, other]
    let p1 ← ElanToolchain.forDirIn h1 none proj
    let p2 ← ElanToolchain.forDirIn h2 none proj
    let p3 ← ElanToolchain.forDirIn h3 none proj
    check "elan home: the default is IDEiL's version (stable, the newest release installed)"
      (p1 == .ok (own, "elan's default")) s!"{repr p1}"
    check "elan home: the default is another installed version"
      (p2 == .ok (other, "elan's default")) s!"{repr p2}"
    check "elan home: no default" (p3 == .error "elan has no default toolchain") s!"{repr p3}"
    check "elan home: a home with neither settings nor toolchains is no elan"
      ((← ElanToolchain.forDirIn (dir / "none") none proj) == .error "elan is not installed") ""
    -- the routes: elan's choice routed like a named toolchain; none starts nothing
    let bin : System.FilePath := "/tc/bin"
    let r1 := Ideil.Project.routeOf (some own) none none (.elan "elan's default")
    let r2 := Ideil.Project.routeOf (some other) (some bin) none (.elan "elan's default")
    let r2m := Ideil.Project.routeOf (some other) none none (.elan "elan's default")
    let r3 := Ideil.Project.routeOf none none none (.unresolved "elan has no default toolchain")
    check "elan route: IDEiL's version keeps IDEiL's engines" (r1 == .own) s!"{repr r1}"
    check "elan route: another installed version takes the plain server"
      (r2 == .plain bin) s!"{repr r2}"
    check "elan route: not installed or no default starts nothing, with one clear message"
      (match r2m, r3 with
       | .unresolved a, .unresolved b =>
         has a "No lean-toolchain file; elan's default is leanprover/lean4:v4.34.1, which is not \
           installed" && has b "No lean-toolchain file, and elan has no default toolchain"
       | _, _ => false) s!"{repr r2m} {repr r3}"
    let ws : Ideil.Project.Workspace :=
      { root := proj, lakefile := proj / "lakefile.toml", name := "p", toolchain? := none,
        origin := .unresolved "elan has no default toolchain" }
    check "elan route: builds refuse a project with no toolchain"
      ((← ws.toolchainProblem?).any (has · "no engine or build")) ""
  finally
    discard <| (IO.FS.removeDirAll dir).toBaseIO

/-! ## A server that misbehaves -/

/-- A fake server: hover crashes its worker (an error answer, then a `fatalError` progress),
references are never answered, definition makes it exit. Each request is logged as `<method>`. -/
def fakeMisbehavingPy : String := "import sys, json, time
log_path = sys.argv[2]
inp, out = sys.stdin.buffer, sys.stdout.buffer
def log(s):
    with open(log_path, 'a') as f: f.write(s + '\\n')
def send(o):
    b = json.dumps(o, separators=(',', ':'), sort_keys=True).encode()
    out.write(b'Content-Length: %d\\r\\n\\r\\n' % len(b) + b); out.flush()
def read():
    n = None
    while True:
        line = inp.readline()
        if not line: return None
        line = line.strip()
        if not line: break
        if line.startswith(b'Content-Length:'): n = int(line[15:])
    return json.loads(inp.read(n))
uri = ''
version = 0
while True:
    m = read()
    if m is None: break
    meth = m.get('method')
    if meth is None: continue
    if 'id' in m: log(meth)
    if meth == 'initialize':
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': {'capabilities': {}}})
    elif meth == 'textDocument/didOpen':
        uri = m['params']['textDocument']['uri']
        version = m['params']['textDocument']['version']
        send({'jsonrpc': '2.0', 'method': '$/lean/fileProgress',
              'params': {'processing': [], 'textDocument': {'uri': uri, 'version': version}}})
    elif meth == 'textDocument/hover':
        send({'jsonrpc': '2.0', 'id': m['id'],
              'error': {'code': -32603, 'message': 'Server process for file crashed'}})
        time.sleep(0.05)
        r = {'start': {'line': 0, 'character': 0}, 'end': {'line': 1, 'character': 0}}
        send({'jsonrpc': '2.0', 'method': '$/lean/fileProgress',
              'params': {'processing': [{'range': r, 'kind': 2}],
                         'textDocument': {'uri': uri, 'version': version}}})
    elif meth == 'textDocument/references':
        pass
    elif meth == 'textDocument/definition':
        sys.exit(3)
    elif meth == 'shutdown':
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': None})
    elif meth == 'exit':
        sys.exit(0)
    elif 'id' in m:
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': None})
"

/-- Against `fakeMisbehavingPy`: a crash, a request never answered, an exit; and a restart. -/
def misbehaving (check : Check) : IO Unit := do
  let dir ← Ideil.Rt.IO.createTempDir
  try
    let fake ← LeanTests.R6B3Client.writePy dir "fake-misbehaving" fakeMisbehavingPy
    let log := dir / "lsp.log"
    let a := dir / "A.lean"
    IO.FS.writeFile a "def a := 1\n"
    let st ← External.start { cwd := some dir, serverArgs := #[log.toString], goalTimeoutMs := 1500,
                              leanCmd := fake, toolchain := "v4.8.0" }
    let eng := External.Nav.extend st (External.engineOf st)
    eng.openDoc a "def a := 1\n"
    let attempt (act : IO Unit) : IO (String × Nat) := do
      let t0 ← IO.monoMsNow
      let r ← try act; pure "answered"
        catch e => pure ((External.Limits.unavailableText? e).getD s!"other: {e}")
      return (r, (← IO.monoMsNow) - t0)
    let hover := discard <| eng.hoverAt ⟨0, 4⟩
    let (h1, _) ← attempt hover
    let notes ← (List.range 3).mapM fun _ => do return (← eng.status).note?
    let (h2, h2ms) ← attempt hover
    let st1 ← eng.status
    let want := External.Limits.crashedOn "Hover" "v4.8.0" "lean --server"
    check "misbehaving server: a request that crashed the worker switches its feature off"
      (h1 == want && h2 == want && h2ms < 200) s!"{h1} / {h2} ({h2ms} ms)"
    check "misbehaving server: one note for the crash and one for the feature, no engine error"
      (notes.filterMap id == [External.Limits.workerCrashed "v4.8.0" "lean --server", want] &&
       st1.lastError.isNone && !st1.busy) s!"{notes} {st1.lastError}"
    let (s, sms) ← attempt (discard <| eng.referencesAt ⟨0, 4⟩)
    check "misbehaving server: while the worker is stopped, a request answers nothing at once"
      (s == "answered" && sms < 200) s!"{s} {sms} ms"
    -- an edit sends the document again (the server starts a new worker)
    eng.update 1 "def a := 2\n"
    let (r, rms) ← attempt (discard <| eng.referencesAt ⟨0, 4⟩)
    check "misbehaving server: a request never answered ends at its deadline"
      (r == "answered" && rms ≥ 1400 && rms < 3000) s!"{r} {rms} ms"
    let (d, dms) ← attempt (discard <| eng.definitionAt ⟨0, 4⟩)
    let exited ← LeanTests.R6B3Client.waitFor 3000 do
      return (← eng.status).lastError.any (has · "exited")
    let (d2, d2ms) ← attempt (discard <| eng.definitionAt ⟨0, 4⟩)
    check "misbehaving server: a server that exits on a request: no hang, the exit reported"
      (d == "answered" && dms < 2000 && exited && d2 == "answered" && d2ms < 200)
      s!"{d} {dms} ms, {(← eng.status).lastError}, then {d2} {d2ms} ms"
    eng.restart
    let (h3, _) ← attempt hover
    let hovers := (← LeanTests.R6B3Client.logLines log).filter (· == "textDocument/hover")
    check "misbehaving server: a restart asks the crashed feature's server again"
      (h3 == want && hovers.length == 2) s!"{h3} {hovers}"
    eng.shutdown
  finally
    discard <| (IO.FS.removeDirAll dir).toBaseIO

/-- Every quick check of this module. -/
def run (check : Check) : IO Unit := do
  messages check
  elanPure check
  elanHomes check
  misbehaving check

/-! ## The route of a project, as the engine suite's lane reads it -/

/-- The probe (module docstring): the route of the Lake project at `DIR` under this process's elan
home. Exit code 2 when `DIR` is not a Lake project. -/
def probe (args : List String) : IO UInt32 := do
  let [dir] := args | IO.eprintln "toolchain-route: DIR"; return 2
  let some ws ← Ideil.Project.find? dir | IO.eprintln s!"not a Lake project: {dir}"; return 2
  let r ← Ideil.Project.route ws
  IO.println s!"route {r.name}"
  IO.println s!"toolchain {ws.toolchain?.getD "none"}"
  IO.println s!"origin {match ws.origin with
    | .file => "file" | .elan why => s!"elan {why}" | .unresolved why => s!"unresolved {why}"
    | .unreadable why => s!"unreadable {why}" | .notRead => "not read"}"
  IO.println s!"lake {(← Ideil.Project.binDir (some ws)) / "lake"}"
  IO.println s!"problem {(← ws.toolchainProblem?).getD "none"}"
  let refusal ← Ideil.UI.EngineBridge.toolchainRefusal? (ws.root / "X.lean")
  IO.println s!"refusal {refusal.getD "none"}"
  return 0

/-- `L:C` as a position. -/
def posOf? (s : String) : Option Pos :=
  match s.splitOn ":" with
  | [l, c] => do return ⟨← l.toNat?, ← c.toNat?⟩
  | _ => none

/-- `ideil-engine-test --toolchain-crash FILE L:C` (the engine suite's lane `oldtc48crash`): the
code actions on line `L` up to column `C` of `FILE` (a project copy) on its own route, a request
that may crash an old server's worker. Whatever the server does, the request ends within its
deadline, without an engine error; when the worker crashed, the feature is off with its message and
the next request answers at once; a hover afterwards answers. Prints `PASS`/`FAIL` lines and
`toolchain-crash: N passed, M failed`; exit code 1 on a failure. -/
def crashProbe (args : List String) : IO UInt32 := do
  let [file, p] := args | IO.eprintln "toolchain-crash: FILE L:C"; return 2
  let file : System.FilePath := file
  let some pos := posOf? p | IO.eprintln s!"bad position {p}"; return 2
  let passed ← IO.mkRef 0
  let failed ← IO.mkRef 0
  let check (name : String) (ok : Bool) (detail : String := "") : IO Unit := do
    if ok then passed.modify (· + 1); IO.println s!"PASS {name}"
    else failed.modify (· + 1); IO.println s!"FAIL {name}: {detail}"
  let goalMs := 20000
  let (eng, info) ← Ideil.Project.createExternal file (goalTimeoutMs := goalMs)
  IO.println s!"route {(info.route?.map (·.name)).getD "none"}"
  eng.openDoc file (← IO.FS.readFile file)
  let idle ← eng.waitIdle 300000
  -- the status hands out one note per read: every read here is kept
  let st0 ← eng.status
  check "crash probe: the file is checked" idle s!"{st0.lastError}"
  let ask : IO (String × Nat) := do
    let t0 ← IO.monoMsNow
    let r ← try
        let cas ← eng.codeActionsAt ⟨⟨pos.line, 0⟩, pos⟩
        pure s!"answered {cas.size}"
      catch e => pure ((External.Limits.unavailableText? e).getD s!"error {e}")
    return (r, (← IO.monoMsNow) - t0)
  let (r1, ms1) ← ask
  -- the notes the request left (a crashed worker, the feature switched off)
  let notes := st0.note?.toList ++
    (← (List.range 4).filterMapM fun _ => do return (← eng.status).note?)
  let crashed := r1.startsWith "Code actions is off until the engine restarts"
  let stopped := notes.any (has · "stopped with a fatal error")
  IO.println s!"code actions: {r1} ({ms1} ms); notes {notes}"
  check s!"crash probe: the request ends within its deadline ({ms1} ms)"
    (ms1 < goalMs + 2000 && !r1.startsWith "error") r1
  if stopped then
    check s!"crash probe: the worker stopped: said once, the request answers at once ({ms1} ms)"
      (ms1 < 1000 && (notes.filter (has · "stopped")).length == 1) s!"{notes}"
  let st1 ← eng.status
  check "crash probe: no engine error" st1.lastError.isNone s!"{st1.lastError}"
  if crashed then
    let (r2, ms2) ← ask
    check s!"crash probe: switched off, the next request answers at once ({ms2} ms)"
      (r2 == r1 && ms2 < 500) r2
  let t0 ← IO.monoMsNow
  let h ← try eng.hoverAt ⟨pos.line, 0⟩ catch _ => pure none
  let _ := h
  check s!"crash probe: a hover afterwards answers ({(← IO.monoMsNow) - t0} ms)"
    ((← IO.monoMsNow) - t0 < goalMs + 2000)
  eng.shutdown
  IO.println s!"toolchain-crash: {← passed.get} passed, {← failed.get} failed"
  return if (← failed.get) == 0 then 0 else 1

end LeanTests.OtherToolchains
