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
import LeanTests.Support.Permits
import LeanTests.EngineClient

/-!
# Projects on other toolchains: messages, elan's toolchain, a server that misbehaves

The quick checks (`run`, in `ideil-engine-test`, also `--external`):

* the messages (`Ideil.Engine.External.Limits`) name the project's toolchain, say what works and
  what needs a project on Lean 4.36.0 or lean-beam; the status bar's tag names the route; the
  refusals the bridge hands the UI core are the ones the UI core asks for (the audit, the hover in
  the goals);
* elan's toolchain for a Lake project without `lean-toolchain`
  (`Ideil.Project.ElanToolchain`): the settings file, channels, elan's order (`ELAN_TOOLCHAIN`, an
  override, a `lean-toolchain` above, the default), and three scratch elan homes: the default is
  IDEiL's version, another installed version, or none;
* against a fake server: a request pending when the server reports its document's worker gone,
  twice for the same text, switches its feature off for that document until an edit, with one note
  and no engine error (the first report sends the document again); a request the server never
  answers ends at its deadline; a server that exits on a request leaves the next requests
  answering at once and says it exited.

`ideil-engine-test --toolchain-crash FILE L:C` (`crashProbe`): code actions on an old server (Lean
4.8.0) whose worker may end the request abnormally, on a real server.
`ideil-engine-test --toolchain-route DIR` (`probe`): for the Lake project at `DIR`, prints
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
    (has own "Lean 4.36.0" && has own "Lean v4.34.1" && own.startsWith "Verify needs") own
  let own0 := Limits.needsOwnEngine "Verify"
  check "limits: on IDEiL's own toolchain it names the engines" (has own0 "supervised or embedded")
    own0
  let beam := Limits.needsBeam "The scratchpad" "v4.8.0"
  check "limits: a feature of lean-beam names 4.36, 4.36.0 and the project's version"
    (has beam "lean-beam" && has beam "4.36" && has beam "4.36.0" && has beam "Lean v4.8.0") beam
  let lacks := Limits.serverLacks "Rename" "v4.3.0" "lean --server" "textDocument/rename"
  check "limits: a request the server lacks names the version and the request"
    (lacks == "Rename is not available on Lean v4.3.0: its server does not answer \
      textDocument/rename") lacks
  let crash := Limits.crashedOn "Code actions" "v4.8.0" "lean --server"
  check "limits: a request that crashed the worker is off for the file until an edit or a restart"
    (has crash "for this file until it is edited or the engine restarts" &&
     has crash "Lean v4.8.0 worker") crash
  let loop := Limits.workerCrashLoop "v4.8.0" "lean --server"
  check "limits: a worker that crashes every time it starts names the version and the way out"
    (loop.startsWith "The Lean v4.8.0 worker for this file crashed again" &&
     has loop "an edit or Restart Engine") loop
  check "limits: the status tag names the route and the toolchain"
    (Limits.routeTag "plain" "v4.34.1" == " [v4.34.1 · Lean server]" &&
     Limits.routeTag "beam" "v4.36.0-rc2" == " [v4.36.0-rc2 · lean-beam]" &&
     Limits.routeTag "missing" "v4.99.0" == " [v4.99.0 not installed]" &&
     Limits.routeTag "own" "" == "") ""
  check "limits: the check item names the toolchain, or says external"
    (Limits.checkLabel "v4.34.1" == "check: n/a (Lean v4.34.1)" &&
     Limits.checkLabel "" == "check: n/a (external)") ""
  let plain := (Limits.banner "plain" "v4.34.1").getD ""
  check "limits: the plain route's banner: the version, what needs 4.36.0 and lean-beam"
    (plain.startsWith "Lean v4.34.1 project, on its own Lean server. " && has plain "Verify" &&
     has plain "4.36.0" &&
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
     (key "Hover in the goals").any (has · "4.36.0") &&
     (Ideil.UI.EngineBridge.refusalsFor .supervised "").isEmpty) s!"{rs}"
  -- the UI core shows them
  let s0 : Ideil.UI.State :=
    Ideil.UI.State.ofDoc { buf := Ideil.Core.Buffer.ofString "", doc := { path := "/p/A.lean" } }
  let s1 := { s0 with engineLabel := "external idle", engineRefusals := rs }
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
  check "toolchains: with an elan default the default is picked"
    ((← pick "/w/p" dflt) == .ok ("leanprover/lean4:v4.34.1", "elan's default")) ""
  check "elan: ELAN_TOOLCHAIN comes first"
    ((← pick "/w/p" dflt (some "v4.8.0")) == .ok ("leanprover/lean4:v4.8.0", "ELAN_TOOLCHAIN")) ""
  let over := { dflt with overrides := #[("/w", "leanprover/lean4:v4.8.0")] }
  check "elan: an override of a folder above comes before the default"
    ((← pick "/w/p" over) == .ok ("leanprover/lean4:v4.8.0", "elan's override for /w")) ""
  check "elan: a lean-toolchain above comes before an override further up"
    ((← pick "/w/p/q" over (files := [("/w/p", "leanprover/lean4:v4.36.0-rc2\n")])) ==
      .ok ("leanprover/lean4:v4.36.0-rc2", "the lean-toolchain of /w/p")) ""
  check "toolchains: without an elan default the pick is an error"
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
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

/-! ## A server that misbehaves -/

/-- A fake server: hover ends its worker as the server's watchdog reports it (the pending request
answered with `workerCrashed`, then a `fatalError` progress; the dead worker answers nothing more
until a `didChange` starts a new one), references are never answered, definition makes it exit.
Each request is logged as `<method>`. -/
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
def progress(kinds):
    r = {'start': {'line': 0, 'character': 0}, 'end': {'line': 1, 'character': 0}}
    send({'jsonrpc': '2.0', 'method': '$/lean/fileProgress',
          'params': {'processing': [{'range': r, 'kind': k} for k in kinds],
                     'textDocument': {'uri': uri, 'version': version}}})
uri = ''
version = 0
dead = False
while True:
    m = read()
    if m is None: break
    meth = m.get('method')
    if meth is None: continue
    if 'id' in m: log(meth)
    if meth == 'initialize':
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': {'capabilities': {}}})
    elif meth in ('textDocument/didOpen', 'textDocument/didChange'):
        uri = m['params']['textDocument']['uri']
        version = m['params']['textDocument']['version']
        dead = False
        progress([])
    elif dead and 'id' in m:
        pass
    elif meth == 'textDocument/hover':
        send({'jsonrpc': '2.0', 'id': m['id'],
              'error': {'code': -32902, 'message': 'Server process for file crashed'}})
        time.sleep(0.05)
        dead = True
        progress([2])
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

/-- Against `fakeMisbehavingPy`: a request pending when its document's worker is reported gone
(twice: its feature off for that document, until an edit), a request never answered, an exit; and
a restart. -/
def misbehaving (check : Check) : IO Unit := do
  let dir ← Ideil.Rt.IO.createTempDir
  try
    let fake ← LeanTests.EngineClient.writePy dir "fake-misbehaving" fakeMisbehavingPy
    let log := dir / "lsp.log"
    let a := dir / "A.lean"
    IO.FS.writeFile a "def a := 1\n"
    let st ← External.start
      { gate := LeanTests.Support.permit .engine,
        cwd := some dir, serverArgs := #[log.toString], goalTimeoutMs := 1500,
        leanCmd := fake, toolchain := "v4.8.0" }
    let eng := External.Nav.extend st (External.engineOf st)
    eng.openDoc a "def a := 1\n"
    let attempt (act : IO Unit) : IO (String × LeanTests.Support.Span) :=
      LeanTests.Support.timeOf do
        try act; pure "answered"
        catch e => pure ((External.Limits.unavailableText? e).getD s!"other: {e}")
    let hover := discard <| eng.hoverAt ⟨0, 4⟩
    let hovers : IO Nat := do
      return ((← LeanTests.EngineClient.logLines log).filter (· == "textDocument/hover")).length
    -- the first crash: a strike, the worker started again
    let (h1, _) ← attempt hover
    let (s, sms) ← attempt (discard <| eng.referencesAt ⟨0, 4⟩)
    check "misbehaving server: while the worker is reported stopped, a request answers nothing"
      (s == "answered") s
    LeanTests.Support.loadBoundTime check "misbehaving server: while the worker is reported \
      stopped, a request answers nothing at once (within 200 ms)" sms (.ofMs 200) (strict := true)
    let idle1 ← eng.waitIdle 10000
    let st1 ← eng.status
    check "misbehaving server: a crash with a request pending: no switch-off yet, the document \
      is sent again and checked, no note, no engine error"
      (h1 == "answered" && idle1 && st1.note?.isNone && st1.lastError.isNone && !st1.stopped &&
       (← st.recoveries.get) == 1) s!"{h1} {idle1} {st1.note?} {st1.lastError}"
    -- the second crash for the same text: the feature off for this document
    let (h2, _) ← attempt hover
    let (h3, h3ms) ← attempt hover
    let want := External.Limits.crashedOn "Hover" "v4.8.0" "lean --server"
    let idle2 ← eng.waitIdle 10000
    let notes ← (List.range 3).mapM fun _ => do return (← eng.status).note?
    check "misbehaving server: the second crash during the same request switches its feature off \
      for the document, with one note"
      (h2 == want && h3 == want && notes.filterMap id == [want] &&
       (← hovers) == 2) s!"{h2} / {h3} {notes}"
    LeanTests.Support.loadBoundTime check "misbehaving server: a feature switched off for the \
      document answers at once (within 200 ms)" h3ms (.ofMs 200) (strict := true)
    let st2 ← eng.status
    check "misbehaving server: the crash it caused is not counted against the text: sent again, \
      checked, not stopped" (idle2 && !st2.stopped && !st2.busy && (← st.recoveries.get) == 2)
      s!"{idle2} {repr st2}"
    -- an edit: the cause may be gone, the feature is asked again
    eng.update 1 "def a := 2\n"
    let idle3 ← eng.waitIdle 5000
    let (h4, _) ← attempt hover
    check "misbehaving server: an edit switches the feature back on"
      (idle3 && h4 == "answered" && (← hovers) == 3) s!"{idle3} {h4} {← hovers}"
    let idle4 ← eng.waitIdle 10000
    let (r, rms) ← attempt (discard <| eng.referencesAt ⟨0, 4⟩)
    check "misbehaving server: a request never answered ends" (idle4 && r == "answered")
      s!"{idle4} {r}"
    LeanTests.Support.floorCheck check
      "misbehaving server: a request never answered ends no earlier than its deadline (1.5 s, \
        less 100 ms)" rms (.ofMs 1400)
    LeanTests.Support.loadBoundTime check
      "misbehaving server: a request never answered ends at its deadline (within 3 s)" rms
      (.ofMs 3000) (strict := true)
    let (d, dms) ← attempt (discard <| eng.definitionAt ⟨0, 4⟩)
    let exited ← LeanTests.EngineClient.waitFor 3000 do
      return (← eng.status).lastError.any (has · "exited")
    let (d2, d2ms) ← attempt (discard <| eng.definitionAt ⟨0, 4⟩)
    check "misbehaving server: a server that exits on a request: no hang, the exit reported"
      (d == "answered" && exited && d2 == "answered")
      s!"{d}, {(← eng.status).lastError}, then {d2}"
    LeanTests.Support.loadBoundTime check
      "misbehaving server: the request to a server that exits ends within 2 s" dms (.ofMs 2000)
      (strict := true)
    LeanTests.Support.loadBoundTime check
      "misbehaving server: the next request after the exit answers at once (within 200 ms)" d2ms
      (.ofMs 200) (strict := true)
    eng.restart
    let (h5, _) ← attempt hover
    check "misbehaving server: a restart asks the server again"
      (h5 == "answered" && (← hovers) == 4) s!"{h5} {← hovers}"
    eng.shutdown
  finally
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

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
that an old server's worker may end abnormally. Whatever the server does, the request ends within
its deadline, without an engine error; when the worker was reported gone, the feature is off with
its message and the next request answers at once; a hover afterwards answers. Prints
`PASS`/`FAIL` lines and `toolchain-crash: N passed, M failed`; exit code 1 on a failure. -/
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
  let (eng, info) ← Ideil.Project.createExternal (← LeanTests.Support.permit .engine)
    file (goalTimeoutMs := goalMs)
  IO.println s!"route {(info.route?.map (·.name)).getD "none"}"
  eng.openDoc file (← IO.FS.readFile file)
  let idle ← eng.waitIdle 300000
  -- the status hands out one note per read: every read here is kept
  let st0 ← eng.status
  check "crash probe: the file is checked" idle s!"{st0.lastError}"
  let ask : IO (String × LeanTests.Support.Span) := LeanTests.Support.timeOf do
    try
      let cas ← eng.codeActionsAt ⟨⟨pos.line, 0⟩, pos⟩
      pure s!"answered {cas.size}"
    catch e => pure ((External.Limits.unavailableText? e).getD s!"error {e}")
  let bound (name : String) (t limit : LeanTests.Support.Span) : IO Unit :=
    LeanTests.Support.loadBoundTime (fun n ok d => check n ok d) name t limit (strict := true)
  let (r1, ms1) ← ask
  -- the notes the request left (a crashed worker, the feature switched off)
  let notes := st0.note?.toList ++
    (← (List.range 4).filterMapM fun _ => do return (← eng.status).note?)
  let crashed := r1.startsWith "Code actions is off until the engine restarts"
  let stopped := notes.any (has · "stopped with a fatal error")
  LeanTests.Support.say note!"code actions: {r1} ({ms1.msText} ms); notes {notes}"
  check "crash probe: the request ends without an error" (!r1.startsWith "error") r1
  bound "crash probe: the request ends within its deadline" ms1 (.ofMs (goalMs + 2000))
  if stopped then
    check "crash probe: the worker stopped: said once"
      ((notes.filter (has · "stopped")).length == 1) s!"{notes}"
    bound "crash probe: the worker stopped: the request answers at once (within 1 s)" ms1
      (.ofMs 1000)
  let st1 ← eng.status
  check "crash probe: no engine error" st1.lastError.isNone s!"{st1.lastError}"
  if crashed then
    let (r2, ms2) ← ask
    check "crash probe: switched off, the next request gives the same answer" (r2 == r1) r2
    bound "crash probe: switched off, the next request answers at once (within 500 ms)" ms2
      (.ofMs 500)
  let (h, th) ← LeanTests.Support.timeOf (try eng.hoverAt ⟨pos.line, 0⟩ catch _ => pure none)
  let _ := h
  bound "crash probe: a hover afterwards answers within the deadline" th (.ofMs (goalMs + 2000))
  eng.shutdown
  IO.println s!"toolchain-crash: {← passed.get} passed, {← failed.get} failed"
  return if (← failed.get) == 0 then 0 else 1

end LeanTests.OtherToolchains
