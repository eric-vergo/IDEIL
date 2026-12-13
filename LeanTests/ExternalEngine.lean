/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Beam
import Ideil.Project.Engines
import Ideil.UI.EngineBridge
import LeanTests.Support.Check
import LeanTests.Support.Permits
import LeanTests.EngineClient
import LeanTests.DocumentPool

/-!
# External engine: routing, framing, Beam's answers, trust

The quick checks of the LSP client that serves lean-beam and plain `lean --server`, run by
`ideil-engine-test`:

* framing: `readLspBody` ends (`none`) when the stream ends inside a header line, a line of blanks
  included (it threw); `FrameReader` refuses a header line over its cap and reads frames split
  across reads;
* routing: `Beam.leanVersion?`, `Beam.wants` and `Project.routeOf` over the table of
  `Ideil.Project.Engines` (own, Beam, plain, missing), and `Project.route` of a copy of the
  `beam436` fixture when its toolchain is installed;
* Beam's structured goals (`Beam.goalsOfJson?`) on the answer the probe of
  `docs/design/engine-pool-and-lake.md` recorded;
* the wire, against a fake server: a request the server sends before `initialized` is answered
  after it (Lean 4.8's watchdog reads nothing else first and exits otherwise); a document already
  open is made current again without a `didOpen` (a `didChange` only for a changed text);
  `closeDoc` closes one;
* the pool: a per-project member (`Pool.covers`) is held and shown while one of its project's
  documents is;
* trust: a restricted folder gets no server, and nothing is started.

The engine suite's lanes (`tests/engine/run.sh`, `LeanTests.ExternalProbe`) run the real servers.
-/

namespace LeanTests.ExternalEngine

open Lean Ideil.Engine LeanTests.Support

/-- A byte source over `chunks`, one per read, then the end. -/
private def source (chunks : List ByteArray) : IO (IO ByteArray) := do
  let r ← IO.mkRef chunks
  return r.modifyGet fun
    | c :: cs => (c, cs)
    | [] => (.empty, [])

/-- `readLspBody` over `chunks` (one `Client.FrameReader` read each), as text: the body, `none`
at the end, or the exception. -/
private def readOne (chunks : List String) : IO String := do
  let fr ← Client.FrameReader.new (← source (chunks.map (·.toUTF8)))
  match ← fr.next.toBaseIO with
  | .ok (some b) => return String.fromUTF8! b
  | .ok none => return "none"
  | .error e => return s!"error: {e}"

/-- Framing checks. -/
def framing (check : Check) : IO Unit := do
  -- the stream ends on a line of blanks without its newline (taken for the header's end, it threw)
  check "external framing: a stream ending in blanks inside a header ends the reading"
    ((← readOne ["  "]) == "none") (← readOne ["  "])
  check "external framing: a stream ending after a header line and blanks ends the reading"
    ((← readOne ["Content-Length: 2\r\n \r"]) == "none") (← readOne ["Content-Length: 2\r\n \r"])
  check "external framing: a frame split across reads is read whole"
    ((← readOne ["Content-Le", "ngth: 5\r", "\n\r\nab", "cde"]) == "abcde")
    (← readOne ["Content-Le", "ngth: 5\r", "\n\r\nab", "cde"])
  let long := String.ofList (List.replicate (Client.maxHeaderLineBytes + 10) 'x')
  let got ← readOne [long]
  check "external framing: a header line over the cap is refused"
    (got.startsWith "error: LSP header line longer") (got.take 60).toString
  -- the cap holds also when the line's newline comes in the same read, and for one byte a read
  let withNl ← readOne [long ++ "\r\n\r\nab"]
  check "external framing: a header line over the cap is refused when its newline has come"
    (withNl.startsWith "error: LSP header line longer") (withNl.take 60).toString
  let bytes := ((long ++ "\r\n").toList.map (String.singleton ·))
  let oneByOne ← readOne bytes
  check "external framing: a header line over the cap read one byte at a time is refused"
    (oneByOne.startsWith "error: LSP header line longer") (oneByOne.take 60).toString
  let near := String.ofList (List.replicate (Client.maxHeaderLineBytes - 40) 'x')
  let ok ← readOne ((("X-Pad: " ++ near ++ "\r\nContent-Length: 2\r\n\r\nab").toList.map
    (String.singleton ·)))
  check "external framing: a long header line read one byte at a time, under the cap, is read"
    (ok == "ab") (ok.take 60).toString
  -- two frames in one read, then the second after the first
  let two := "Content-Length: 1\r\n\r\naContent-Length: 2\r\n\r\nbc"
  let fr ← Client.FrameReader.new (← source [two.toUTF8])
  let a ← fr.next
  let b ← fr.next
  let c ← fr.next
  check "external framing: two frames in one read, then the end"
    (a.map String.fromUTF8! == some "a" && b.map String.fromUTF8! == some "bc" && c.isNone) ""

/-- Routing checks. -/
def routing (check : Check) : IO Unit := do
  check "external route: toolchain versions"
    (Beam.leanVersion? "leanprover/lean4:v4.36.0-rc2" == some (4, 36, 0) &&
     Beam.leanVersion? "v4.34.1" == some (4, 34, 1) &&
     Beam.leanVersion? "4.8.0" == some (4, 8, 0) &&
     Beam.leanVersion? "leanprover/lean4:nightly-2026-11-01" == none &&
     Beam.leanVersion? "stable" == none) ""
  check "external route: Beam from 4.36 (and for a toolchain that names no version)"
    (Beam.wants "leanprover/lean4:v4.36.0-rc2" && Beam.wants "leanprover/lean4:v4.37.1" &&
     Beam.wants "leanprover/lean4:v5.0.0" && !Beam.wants "leanprover/lean4:v4.35.9" &&
     !Beam.wants "leanprover/lean4:v4.8.0" && Beam.wants "leanprover/lean4:nightly-2026-11-01") ""
  let bin : System.FilePath := "/e/toolchains/x/bin"
  let plug : System.FilePath := "/e/toolchains/x/lib/lean-beam/libbeam_Beam_LSP.dylib"
  let r := Ideil.Project.routeOf
  check "external route: the table (own, beam, plain, missing)"
    (r none none none == .own && r (some "") none none == .missing "" &&
     r (some "not a toolchain!") none none == .missing "not a toolchain!" &&
     r (some Ideil.Project.ideilToolchain) (some bin) (some plug) == .own &&
     r (some "leanprover/lean4:v4.36.0-rc2") (some bin) (some plug) == .beam bin plug &&
     r (some "leanprover/lean4:v4.36.0-rc2") (some bin) none == .plain bin &&
     r (some "leanprover/lean4:v4.34.1") (some bin) (some plug) == .plain bin &&
     r (some "leanprover/lean4:v4.8.0") (some bin) none == .plain bin &&
     r (some "leanprover/lean4:v4.34.1") none none == .missing "leanprover/lean4:v4.34.1") ""
  check "external route: Beam's server arguments"
    (Beam.serverArgs plug == #[s!"--plugin={plug}", "-Dexperimental.module=true"]) ""
  -- the real fixture on this machine, when its toolchain is installed
  let tmp ← Ideil.Rt.IO.createTempDir
  try
    let fx := (← IO.currentDir) / "tests" / "fixtures" / "beam436"
    let proj := tmp / "beam436"
    IO.FS.createDirAll proj
    for f in ["lakefile.toml", "lean-toolchain"] do
      IO.FS.writeFile (proj / f) (← IO.FS.readFile (fx / f))
    let some ws ← Ideil.Project.find? proj | check "external route: beam436 copy" false ""
    match ← Ideil.Project.toolchainBin? ws with
    | none => IO.println s!"SKIP external route of beam436 ({ws.toolchain?} not installed)"
    | some b =>
      let got ← Ideil.Project.route ws
      let want := if ← (b.parent.getD b / Beam.pluginRel).pathExists then "beam" else "plain"
      check "external route: the beam436 fixture's installed toolchain" (got.name == want)
        s!"{repr got}"
  finally
    discard <| (Ideil.Rt.IO.removeAll tmp).toBaseIO

/-- The goals Beam's `$/lean/goalsPrev` answered on the fixture (the recorded transcript). -/
def beamGoals (check : Check) : IO Unit := do
  let j := json% {goals: [{goalPrefix: "⊢ ", hyps: [{names: ["a", "b"], type: "Nat"}],
    target: "a + b + (a + b) = a + a + (b + b)"}]}
  let g := Beam.goalsOfJson? j
  check "external Beam goals: hypotheses and target"
    (match g with
     | some { goals := #[g], .. } =>
       g.type == "a + b + (a + b) = a + a + (b + b)" && g.goalPrefix == "⊢ " &&
       g.hyps.map (·.names) == #[#["a", "b"]] && g.hyps.map (·.type) == #["Nat"]
     | _ => false) s!"{repr g}"
  check "external Beam goals: anything else is none"
    ((Beam.goalsOfJson? .null).isNone && (Beam.goalsOfJson? (json% {x: 1})).isNone) ""

/-- A fake server that behaves as Lean 4.8's watchdog at the start: after answering `initialize`
it sends `client/registerCapability` and then requires `initialized` as the next message (it logs
`bad-order` and exits with 1 otherwise). Each message is logged as `<method> <file name>` (the
document's, for document notifications), a response as `response <id>`. -/
def fakeOldServerPy : String := "import sys, json, os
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
m = read()
log(m['method'])
send({'jsonrpc': '2.0', 'id': m['id'], 'result': {'capabilities': {}}})
send({'jsonrpc': '2.0', 'id': 'reg', 'method': 'client/registerCapability',
      'params': {'registrations': []}})
m = read()
if m.get('method') != 'initialized':
    log('bad-order'); sys.exit(1)
log('initialized')
while True:
    m = read()
    if m is None: break
    meth = m.get('method')
    if meth is None:
        log('response %s' % m.get('id')); continue
    td = m.get('params', {}).get('textDocument', {}) if isinstance(m.get('params'), dict) else {}
    name = os.path.basename(td.get('uri', '')) if 'uri' in td else ''
    log(('%s %s' % (meth, name)).strip())
    if meth == 'shutdown':
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': None})
    elif meth == 'exit':
        sys.exit(0)
"

/-- Against `fakeOldServerPy`: the handshake's order, documents kept open, `closeDoc`. -/
def wire (check : Check) : IO Unit := do
  let dir ← Ideil.Rt.IO.createTempDir
  try
    let fake ← EngineClient.writePy dir "fake-old-lean" fakeOldServerPy
    let log := dir / "lsp.log"
    let a := dir / "A.lean"
    let b := dir / "B.lean"
    IO.FS.writeFile a "def a := 1\n"
    IO.FS.writeFile b "def b := 2\n"
    let eng ← External.create (LeanTests.Support.permit .engine)
      (cwd := some dir) (serverArgs := #[log.toString])
      (goalTimeoutMs := 300) (leanCmd := fake)
    eng.openDoc a "def a := 1\n"
    eng.openDoc b "def b := 2\n"
    eng.openDoc a "def a := 1\n"
    eng.openDoc b "def b := 3\n"
    eng.closeDoc a
    let _ ← EngineClient.waitFor 2000 do
      return (← EngineClient.logLines log).contains "textDocument/didClose A.lean"
    let st ← eng.status
    eng.shutdown
    let lines ← EngineClient.logLines log
    check "external wire: a server request before `initialized` is answered after it"
      (lines.take 3 == ["initialize", "initialized", "response reg"] && st.lastError.isNone)
      s!"{lines} {st.lastError}"
    check "external wire: an open document is made current again, not opened again; closeDoc"
      ((lines.drop 3).take 4 == ["textDocument/didOpen A.lean", "textDocument/didOpen B.lean",
        "textDocument/didChange B.lean", "textDocument/didClose A.lean"]) s!"{lines}"
  finally
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

/-- The `lean --server` processes among `pid`'s descendants (`ps` of each); `none` when the list
of descendants (`Rt.IO.descendants?`) or one `ps` did not answer within its 2 s limit, which no
check reads as "no server". -/
private def leanChildren (pid : Nat) (limitMs : Nat := 2000) : IO (Option (Array String)) := do
  let mut out := #[]
  let some ds ← Ideil.Rt.IO.descendants? pid (limitMs := limitMs) | return none
  for p in ds do
    let some o ← Ideil.Rt.IO.runUngated
      { cmd := "ps", args := #["-o", "command=", "-p", toString p] }
        (some limitMs) | return none
    let c := o.stdout.trimAscii.toString
    if (c.splitOn "lean --server").length > 1 then out := out.push c
  return some out

/-- A restricted folder gets no external engine (the server runs the project's code: Beam's
`runAt` runs any Lean, IO included): `createEngine` refuses before anything runs, and no `lean`
process is started. -/
def trust (check : Check) : IO Unit := do
  let tmp ← Ideil.Rt.IO.createTempDir
  let old ← Ideil.Project.Trust.override.get
  try
    let fx := (← IO.currentDir) / "tests" / "fixtures" / "beam436"
    let proj := tmp / "beam436"
    IO.FS.createDirAll (proj / "Beam436")
    for f in ["lakefile.toml", "lean-toolchain", "Beam436/Basic.lean"] do
      IO.FS.writeFile (proj / f) (← IO.FS.readFile (fx / f))
    let empty := tmp / "trust"
    IO.FS.writeFile empty ""
    Ideil.Project.Trust.override.set (some (.store (some empty)))
    let file := proj / "Beam436" / "Basic.lean"
    -- every start of this process is recorded (the test build's record of starts) while the engine
    -- is asked for; the refusal is the decision, so the record read after it holds every start
    -- that the decision made. This holds only while every engine start is synchronous with the
    -- decision: a start that code began later (a task that starts a server some time after the
    -- refusal) would not be in the record yet. The product's own guard is the permit: a start of
    -- a folder's code takes a `Permit`, which only `Permit.ask` gives, after the installed trust
    -- decision allowed that path; there is no record of starts and no refusal kept per folder
    let starts := tmp / "starts"
    IO.FS.writeFile starts ""
    let hooks ← Ideil.Rt.TestHooks.table.get
    let read (h : Ideil.Rt.TestHooks.Hook) : IO (Option String) :=
      if h == .spawnLog then pure (some starts.toString) else
        match hooks with
        | some t => t.read h
        | none => pure none
    Ideil.Rt.TestHooks.table.set (some { read, names := (hooks.map (·.names)).getD #[] })
    let thrown ← try
        discard <| Ideil.UI.EngineBridge.createEngine {} .external file
        pure ""
      catch e => pure (toString e)
      finally Ideil.Rt.TestHooks.table.set hooks
    -- (a start of this folder runs in it: the record's second column)
    let mine := ((← IO.FS.readFile starts).splitOn "\n").filter fun l =>
      ((l.splitOn "\t").getD 1 "").startsWith proj.toString
    let kids ← leanChildren (← IO.Process.getPID).toNat
    check "external trust: a restricted folder gets no server, and nothing is started"
      (thrown.contains "Restricted mode" && mine.isEmpty && kids == some #[] &&
       !(← (proj / ".lake").pathExists)) s!"{thrown} {mine} {kids}"
  finally
    Ideil.Project.Trust.override.set old
    discard <| (Ideil.Rt.IO.removeAll tmp).toBaseIO

/-- The pool's decisions for a per-project member (the external engine's). -/
def pool (check : Check) : IO Unit := do
  let c := Pool.covers
  check "external pool: a project's member covers its root's documents, nothing else"
    (c "project:/w" #["/w/A.lean"] && c "project:/w" #["/x.lean", "/w/sub/B.lean"] &&
     !c "project:/w" #["/wx/A.lean"] && !c "project:/w" #[] && c "/w/A.lean" #["/w/A.lean"] &&
     !c "/w/A.lean" #["/w/B.lean"] && c "project:/x/L.lean" #["/x/L.lean"]) ""
  let m (k : String) : Pool.Member Unit :=
    { key := k, engine := LeanTests.DocumentPool.nullEngine, state := () }
  let p : Pool Unit := { members := #[m "project:/w", m "/v/C.lean"] }
  check "external pool: a project's member is held while one of its files is open"
    (p.unheld #["/w/A.lean", "/v/C.lean"] == #[] && p.unheld #["/v/C.lean"] == #["project:/w"] &&
     p.levelChanges #["/w/B.lean"] == #[("/v/C.lean", true)]) ""

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  framing check
  routing check
  beamGoals check
  wire check
  pool check
  trust check

end LeanTests.ExternalEngine
