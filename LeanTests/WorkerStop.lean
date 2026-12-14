/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.External.Nav
import Ideil.Project.Engines
import LeanTests.Support.Check
import LeanTests.Support.Permits
import LeanTests.EngineClient

/-!
# A worker that stops, against a fake server

The external engine's rule for a file worker the server reports stopped (a `fatalError` progress,
`Ideil.Engine.External`, "A worker that stops"), against a fake server whose documents behave by
a word in their text, as Lean's servers do:

* `IMPORTFAIL`: the worker itself reports the stop and stays alive (imports that do not build):
  the document is stopped at once, one note, requests answer at once, nothing is sent again;
* `CRASHONCE`: the worker dies once (as a kill does: Lean's watchdog reports it, and the dead
  worker answers nothing until a `didChange`): the document is sent again and checked, no note;
* `CRASHLOOP`: the worker dies every time it starts: sent again once, then stopped with the
  crash note;
* `STREAM`: a long check (busy progress every millisecond) while another document's worker stops:
  its report is not lost to the progress rate limit;
* `LATE`: an edit to it is answered with a stop report for the version before, then the new
  version is checked: the late report is ignored;
* a document that stops in the background is announced when it is shown again;
* while a document is stopped, a goals request (`recover := true`, as Beam's are) answers at
  once and sends nothing.

`realMissingRoute` runs IDEiL's own `lean --server` on a project whose toolchain is not installed,
on a file whose import does not exist: the stop note names the Lean that runs (IDEiL's own), not
the project's toolchain.

`ideil-engine-test --worker-stop` runs these alone; `--external` and the full run include them.
-/

namespace LeanTests.WorkerStop

open Lean Ideil.Engine LeanTests.Support
open Ideil.Engine.External
open LeanTests.EngineClient (msBound)

/-- Whether `s` contains `t`. -/
def has (s t : String) : Bool := (s.splitOn t).length > 1

/-- The fake server (module docstring); each request is logged as `<method>`, each `didChange` as
`didChange <version>`. -/
def fakeStopPy : String := "import sys, json, time, threading
log_path = sys.argv[2]
inp, out = sys.stdin.buffer, sys.stdout.buffer
lock = threading.Lock()
def log(s):
    with lock:
        with open(log_path, 'a') as f: f.write(s + '\\n')
def send(o):
    b = json.dumps(o, separators=(',', ':'), sort_keys=True).encode()
    with lock:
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
def progress(uri, version, kinds):
    r = {'start': {'line': 0, 'character': 0}, 'end': {'line': 1, 'character': 0}}
    send({'jsonrpc': '2.0', 'method': '$/lean/fileProgress',
          'params': {'processing': [{'range': r, 'kind': k} for k in kinds],
                     'textDocument': {'uri': uri, 'version': version}}})
def stream(uri, version):
    end = time.time() + 3
    while time.time() < end:
        progress(uri, version, [1])
        time.sleep(0.001)
    progress(uri, version, [])
docs = {}
crashed_once = set()
def check(uri, version, text, change):
    dead = False
    if 'IMPORTFAIL' in text:
        progress(uri, version, [2])
    elif 'CRASHLOOP' in text or ('CRASHONCE' in text and uri not in crashed_once):
        crashed_once.add(uri)
        dead = True
        progress(uri, version, [2])
    elif 'STREAM' in text:
        threading.Thread(target=stream, args=(uri, version), daemon=True).start()
    elif 'LATE' in text and change:
        progress(uri, version - 1, [2])
        progress(uri, version, [])
    else:
        progress(uri, version, [])
    docs[uri] = {'version': version, 'dead': dead}
while True:
    m = read()
    if m is None: break
    meth = m.get('method')
    if meth is None: continue
    p = m.get('params') or {}
    if 'id' in m: log(meth)
    if meth == 'initialize':
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': {'capabilities': {}}})
    elif meth == 'textDocument/didOpen':
        td = p['textDocument']
        check(td['uri'], td['version'], td['text'], False)
    elif meth == 'textDocument/didChange':
        td = p['textDocument']
        log('didChange %d' % td['version'])
        check(td['uri'], td['version'], p['contentChanges'][0]['text'], True)
    elif meth == 'shutdown':
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': None})
    elif meth == 'exit':
        sys.exit(0)
    elif 'id' in m:
        uri = (p.get('textDocument') or {}).get('uri') or p.get('uri')
        if uri in docs and docs[uri]['dead']:
            continue
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': None})
"

/-- How many `didChange`s the fake server got. -/
def changes (log : System.FilePath) : IO Nat := do
  return ((← LeanTests.EngineClient.logLines log).filter (·.startsWith "didChange")).length

/-- The notes `status` hands out over `n` reads. -/
def notesOf (eng : Engine) (n : Nat := 4) : IO (List String) := do
  return (← (List.range n).mapM fun _ => do return (← eng.status).note?).filterMap id

/-- `act`'s result and its wall time, as a measured time (`timeOf`), compared only through the
support module (`loadBoundTime`: not judged on a loaded machine). -/
def timed {α : Type} (act : IO α) : IO (α × LeanTests.Support.Span) := timeOf act

/-- The checks against `fakeStopPy` (module docstring). -/
def fake (check : Check) : IO Unit := do
  let dir ← Ideil.Rt.IO.createTempDir
  try
    let py ← LeanTests.EngineClient.writePy dir "fake-stop" fakeStopPy
    let log := dir / "lsp.log"
    let start : IO (State × Engine) := do
      let st ← External.start
        { gate := LeanTests.Support.permit .engine,
          cwd := some dir, serverArgs := #[log.toString],
          goalTimeoutMs := 1500, leanCmd := py, toolchain := "v4.8.0" }
      return (st, External.Nav.extend st (External.engineOf st))
    let file (n text : String) : IO (System.FilePath × String) := do
      IO.FS.writeFile (dir / n) text
      return (dir / n, text)
    let alive := Limits.workerCrashed "v4.8.0" "lean --server"
    let loopNote := Limits.workerCrashLoop "v4.8.0" "lean --server"
    -- imports that do not build: the worker stays alive
    let (st, eng) ← start
    let (pI, tI) ← file "Imp.lean" "import Missing -- IMPORTFAIL\n"
    eng.openDoc pI tI
    let (idle, ms) ← timed (eng.waitIdle 10000)
    let s1 ← eng.status
    let notes := s1.note?.toList ++ (← notesOf eng)
    check "worker stop: imports that do not build: stopped, one note, nothing sent again"
      (idle && s1.stopped && !s1.busy && notes == [alive] &&
       (← changes log) == 0 && s1.lastError.isNone) s!"{idle} {repr s1} {notes}"
    loadBoundTime check "worker stop: imports that do not build: stopped at once" ms
      (msBound stopProbeMs) (strict := true)
    let (h, hms) ← timed (eng.hoverAt ⟨0, 2⟩)
    let (g, gms) ← timed (eng.goalsAt ⟨0, 2⟩)
    let (r, rms) ← timed (External.callDoc st "$/lean/goalsPrev"
      (fun d => External.docVersionPosParams d ⟨0, 2⟩) 1500 (recover := true))
    let failed := match r with
      | .failed why => why == stoppedReason
      | _ => false
    check "worker stop: while stopped, hover, goals and Beam's goals answer, send nothing"
      (h.isNone && g.isNone && failed && (← changes log) == 0) ""
    loadBoundTime check "worker stop: while stopped, hover, goals and Beam's goals answer at once"
      (LeanTests.Support.Span.largest #[hms, gms, rms]) (msBound 200) (strict := true)
    -- a crash once (a kill): sent again, checked, no note
    let (pC, tC) ← file "Once.lean" "def x := 1 -- CRASHONCE\n"
    eng.openDoc pC tC
    let idleC ← eng.waitIdle 10000
    let sC ← eng.status
    let notesC := sC.note?.toList ++ (← notesOf eng)
    check "worker stop: a worker killed once: sent again and checked, no note, not stopped"
      (idleC && !sC.stopped && !sC.busy && notesC.isEmpty && (← changes log) == 1 &&
       (← st.recoveries.get) == 1)
      s!"{idleC} {repr sC} {notesC} {← changes log} {← st.recoveries.get}"
    -- a crash every time: one more try, then stopped with the crash note
    let (pL, tL) ← file "Loop.lean" "def y := 1 -- CRASHLOOP\n"
    eng.openDoc pL tL
    let idleL ← eng.waitIdle 15000
    let sL ← eng.status
    let notesL := sL.note?.toList ++ (← notesOf eng)
    check "worker stop: a worker that crashes every time: sent again once, then stopped, one note"
      (idleL && sL.stopped && notesL == [loopNote] && (← changes log) == 2)
      s!"{idleL} {repr sL} {notesL} {← changes log}"
    -- a late report for the version before an edit is ignored
    let (pT, tT) ← file "Late.lean" "def z := 1\n"
    eng.openDoc pT tT
    discard <| eng.waitIdle 5000
    eng.update 1 "def z := 2 -- LATE\n"
    IO.sleep 300
    let idleT ← eng.waitIdle 5000
    let sT ← eng.status
    check "worker stop: a stop report for the version before an edit is ignored"
      (idleT && !sT.stopped && !sT.busy) s!"{repr sT}"
    -- a document that stops in the background is announced when it is shown
    let (pB, tB) ← file "Back.lean" "import Gone -- IMPORTFAIL\n"
    eng.openDoc pB tB
    eng.openDoc pT "def z := 2 -- LATE\n"
    IO.sleep 500
    let notesFg := (← notesOf eng)
    eng.openDoc pB tB
    let sB ← eng.status
    let notesB := sB.note?.toList ++ (← notesOf eng)
    check "worker stop: a document stopped in the background is announced when it is shown"
      (notesFg.isEmpty && sB.stopped && notesB == [alive]) s!"{notesFg} {repr sB} {notesB}"
    eng.shutdown
    -- a long check of one document while another one's worker stops
    let (st2, eng2) ← start
    let (pS, tS) ← file "Stream.lean" "def big := 1 -- STREAM\n"
    let (pF, tF) ← file "Fail.lean" "import Nope -- IMPORTFAIL\n"
    eng2.openDoc pS tS
    IO.sleep 300
    eng2.openDoc pF tF
    -- every status read hands out a note: the ones read while waiting are kept
    let seen ← IO.mkRef ([] : List String)
    let stopped ← LeanTests.EngineClient.waitFor 2500 do
      let s ← eng2.status
      seen.modify (· ++ s.note?.toList)
      return s.stopped
    let notesF := (← seen.get) ++ (← notesOf eng2)
    check "worker stop: a stop report among another document's busy progress is not lost"
      (stopped && notesF == [alive] && (← st2.recoveries.get) == 0) s!"{stopped} {notesF}"
    eng2.shutdown
  finally
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

/-- IDEiL's own server on a project whose toolchain is not installed (route `missing`), on a file
whose import does not exist: its worker stops alive, and the note names IDEiL's server, not the
project's toolchain. -/
def realMissingRoute (check : Check) : IO Unit := do
  let dir ← Ideil.Rt.IO.createTempDir
  try
    let proj := dir / "p"
    IO.FS.createDirAll (proj / "P")
    IO.FS.writeFile (proj / "lakefile.toml") "name = \"p\"\n"
    IO.FS.writeFile (proj / "lean-toolchain") "leanprover/lean4:v4.99.0\n"
    let f := proj / "P" / "A.lean"
    let text := "import Does.Not.Exist\n\ntheorem t : True := trivial\n"
    IO.FS.writeFile f text
    let (eng, info) ← Ideil.Project.createExternal (← LeanTests.Support.permit .engine)
      f (goalTimeoutMs := 5000)
    eng.openDoc f text
    let idle ← eng.waitIdle 60000
    let s ← eng.status
    let notes := s.note?.toList ++ (← notesOf eng)
    let route := (info.route?.map (·.name)).getD "none"
    check "worker stop: on a missing toolchain the note names the server that runs (IDEiL's own)"
      (route == "missing" && idle && s.stopped &&
       notes.any (·.startsWith "The worker of lean --server for this file stopped") &&
       !notes.any (has · "v4.99.0")) s!"{route} {idle} {repr s} {notes}"
    eng.shutdown
  finally
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

/-- A stand-in server that answers `initialize` and then never reads its input again. -/
def deafPy : String := "import sys, json, time
inp, out = sys.stdin.buffer, sys.stdout.buffer
n = None
while True:
    line = inp.readline()
    if not line: sys.exit(0)
    line = line.strip()
    if not line: break
    if line.startswith(b'Content-Length:'): n = int(line[15:])
m = json.loads(inp.read(n))
b = json.dumps({'jsonrpc': '2.0', 'id': m['id'], 'result': {'capabilities': {}}}).encode()
out.write(b'Content-Length: %d\\r\\n\\r\\n' % len(b) + b); out.flush()
time.sleep(600)
"

/-- A server that stops reading its input: a frame larger than the pipe never goes out, so the
write's deadline stops the server; the write, a request, closing a document and the quit all end
in bounded time, the stop is reported, and a restart starts a new server. -/
def deafServer (check : Check) : IO Unit := do
  let dir ← Ideil.Rt.IO.createTempDir
  try
    let py ← LeanTests.EngineClient.writePy dir "deaf" deafPy
    let st ← External.start
      { gate := LeanTests.Support.permit .engine,
        cwd := some dir, goalTimeoutMs := 1000, leanCmd := py,
        writeDeadlineMs := 1500 }
    let eng := External.Nav.extend st (External.engineOf st)
    let big := String.join (List.replicate 20000 "def x := 1 -- padding padding padding\n")
    let f := dir / "Big.lean"
    let (_, openMs) ← timed (eng.openDoc f big)
    let s1 ← eng.status
    check "deaf server: a frame it never takes is given up, the server stopped"
      (s1.lastError.any (has · "stopped reading its input")) s!"{s1.lastError}"
    loadBoundTime check "deaf server: a frame it never takes is given up at its deadline" openMs
      (msBound 4000) (strict := true)
    let (_, hms) ← timed (eng.hoverAt ⟨0, 4⟩)
    let (_, cms) ← timed (eng.closeDoc f)
    loadBoundTime check "deaf server: then a request answers at once" hms (msBound 1500)
      (strict := true)
    loadBoundTime check "deaf server: then closing a document answers at once" cms (msBound 500)
      (strict := true)
    let pid1 := (← eng.status).label
    eng.restart
    let s2 ← eng.status
    check "deaf server: Restart Engine starts a new server"
      (s2.label != pid1 && s2.lastError.isNone) s!"{pid1} -> {s2.label} {s2.lastError}"
    -- the quit while a frame is stuck: no orderly shutdown through the blocked pipe
    let t ← IO.asTask (prio := .dedicated) (eng.openDoc f big)
    IO.sleep 300
    let (_, qms) ← timed eng.shutdown
    let _ := t.get
    loadBoundTime check "deaf server: the quit while a write is stuck does not wait for it" qms
      (msBound 1000) (strict := true)
  finally
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

/-- The server's memory from one process table: the server, its workers and their children,
nothing else. -/
def treeRss (check : Check) : IO Unit := do
  let table := "  1     0  100\n 50     1  1000\n 51    50  2000\n 52    51  300\n" ++
    " 60     1  9999\n" ++
    " 53    50  4000\n"
  check "memory: the server's tree from one process table"
    (External.treeRssKb 50 table == 7300 && External.treeRssKb 52 table == 300 &&
     External.treeRssKb 77 table == 0) s!"{External.treeRssKb 50 table}"
  -- this process: its own line at least
  let some o ← Ideil.Rt.IO.runUngated
    { cmd := "/bin/ps", args := #["-ax", "-o", "pid=,ppid=,rss="] }
      (some 2000) | check "memory: /bin/ps runs" false ""; return
  check "memory: this process's own resident memory is read"
    (External.treeRssKb (← IO.Process.getPID).toNat o.stdout > 0) ""

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  treeRss check
  fake check
  deafServer check
  realMissingRoute check

end LeanTests.WorkerStop
