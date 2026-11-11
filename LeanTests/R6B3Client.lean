import Ideil.Engine.External
import Ideil.Engine.Supervised
import LeanTests.Support.Check
import LeanTests.Support.TempDir

/-! Checks of the engine client: what `External` and `Supervised` put on the wire and report, each
driven against a scripted fake child (a small Python or shell program standing in for
`lean --server` or the worker): request ids, the messages of an orderly shutdown and their order,
the kill when the child does not exit, status strings of a child that dies, a request to a dead
child, a timed-out request, an answer to a server-to-client request. Run by `ideil-engine-test`. -/

namespace LeanTests.R6B3Client

open Ideil.Engine LeanTests.Support

/-- A fake `lean --server`: LSP over stdio, every message it gets logged as one line
(`<method> <id>`, `<method>` for a notification, `response <id> <result>`) to the file named by
its second argument; the third is the mode (`normal`, `noexit`: ignores `exit`). It answers
`initialize`, `waitForDiagnostics` and `shutdown`, never `$/lean/plainGoal`; on `didOpen` it sends
a busy progress, one diagnostic and an idle progress; before it answers `waitForDiagnostics` it
sends a server-to-client request. -/
def fakeLspPy : String := "import sys, json
log_path, mode = sys.argv[2], sys.argv[3]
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
def rng(l): return {'start': {'line': l, 'character': 0}, 'end': {'line': l + 1, 'character': 0}}
while True:
    m = read()
    if m is None:
        log('eof'); break
    meth, mid = m.get('method'), m.get('id')
    if meth is None:
        log('response %s %s' % (mid, json.dumps(m.get('result')))); continue
    log(meth if mid is None else '%s %s' % (meth, mid))
    if meth == 'initialize':
        send({'jsonrpc': '2.0', 'id': mid, 'result': {'capabilities': {}}})
    elif meth == 'textDocument/didOpen':
        uri = m['params']['textDocument']['uri']
        td = {'uri': uri, 'version': 0}
        send({'jsonrpc': '2.0', 'method': '$/lean/fileProgress',
              'params': {'textDocument': td, 'processing': [{'range': rng(5), 'kind': 1}]}})
        send({'jsonrpc': '2.0', 'method': 'textDocument/publishDiagnostics',
              'params': {'uri': uri, 'version': 0,
                         'diagnostics': [{'range': rng(1), 'severity': 1, 'message': 'bad'}]}})
        send({'jsonrpc': '2.0', 'method': '$/lean/fileProgress',
              'params': {'textDocument': td, 'processing': []}})
    elif meth == 'textDocument/waitForDiagnostics':
        send({'jsonrpc': '2.0', 'id': 'r1', 'method': 'workspace/semanticTokens/refresh'})
        send({'jsonrpc': '2.0', 'id': mid, 'result': {}})
    elif meth == 'shutdown':
        send({'jsonrpc': '2.0', 'id': mid, 'result': None})
    elif meth == 'exit' and mode != 'noexit':
        log('bye'); sys.exit(0)
"

/-- A fake worker (`ideil-engine --serve`): one JSON line per message, each request logged as
`<request> <id>` to the file named by its first argument; the second is the mode (`normal`,
`noexit`: answers `shutdown` but keeps running). It answers `waitIdle` (true) and `shutdown`,
never `goalsAt`. -/
def fakeWorkerPy : String := "import sys, json
log_path, mode = sys.argv[1], sys.argv[2]
def log(s):
    with open(log_path, 'a') as f: f.write(s + '\\n')
def send(o):
    sys.stdout.write(json.dumps(o, separators=(',', ':')) + '\\n'); sys.stdout.flush()
for line in sys.stdin:
    m = json.loads(line)
    req = m['req']
    name = req if isinstance(req, str) else next(iter(req))
    log('%s %d' % (name, m['id']))
    if name == 'waitIdle':
        send({'id': m['id'], 'resp': {'bool': {'b': True}}})
    elif name == 'shutdown':
        send({'id': m['id'], 'resp': 'unit'})
        if mode != 'noexit':
            log('bye'); sys.exit(0)
log('eof')
"

/-- An executable `dir/name` running `body` with `/bin/sh`. -/
def writeSh (dir : System.FilePath) (name body : String) : IO String := do
  let p := dir / name
  IO.FS.writeFile p ("#!/bin/sh\n" ++ body ++ "\n")
  IO.setAccessRights p { user := { read := true, write := true, execution := true } }
  return p.toString

/-- An executable `dir/name` that runs the Python program `py` (isolated mode) with its
arguments. -/
def writePy (dir : System.FilePath) (name py : String) : IO String := do
  IO.FS.writeFile (dir / s!"{name}.py") py
  writeSh dir name s!"exec python3 -I \"$0.py\" \"$@\""

/-- The log's lines (empty when there is none yet). -/
def logLines (p : System.FilePath) : IO (List String) := do
  if !(← p.pathExists) then return []
  return ((← IO.FS.readFile p).splitOn "\n").filter (!·.isEmpty)

/-- Polls `cond` every 20 ms for at most `ms`; whether it held. -/
def waitFor (ms : Nat) (cond : IO Bool) : IO Bool := do
  let deadline := (← IO.monoMsNow) + ms
  repeat
    if ← cond then return true
    if (← IO.monoMsNow) ≥ deadline then return false
    IO.sleep 20
  return false

/-- The pid in a status label `… (pid N)…`. -/
def pidOf (label : String) : Option Nat :=
  match label.splitOn "(pid " with
  | [_, rest] => (rest.takeWhile Char.isDigit).toString.toNat?
  | _ => none

/-- Whether process `pid` still exists (`ps -p`). -/
def running (pid : Nat) : IO Bool := do
  let o ← IO.Process.output { cmd := "ps", args := #["-o", "pid=", "-p", toString pid] }
  return o.exitCode == 0 && !o.stdout.trimAscii.isEmpty

/-- Milliseconds `act` took, with its result. -/
def timed {α : Type} (act : IO α) : IO (α × Nat) := do
  let t0 ← IO.monoMsNow
  let a ← act
  return (a, (← IO.monoMsNow) - t0)

/-! ## External (`lean --server`) -/

def externalTests (check : Check) (dir : System.FilePath) : IO Unit := do
  let fake ← writePy dir "fake-lean" fakeLspPy
  -- a session: open, diagnostics, a goal request that times out, an orderly shutdown
  let log := dir / "lsp.log"
  let doc := dir / "A.lean"
  IO.FS.writeFile doc "theorem t : True := trivial\n"
  let eng ← External.create (cwd := some dir) (serverArgs := #[log.toString, "normal"])
    (goalTimeoutMs := 300) (leanCmd := fake)
  eng.openDoc doc "theorem t : True := trivial\n"
  let idle ← eng.waitIdle 5000
  let st ← eng.status
  let ds ← eng.diagnostics
  check "engine client: external waitIdle answered" idle ""
  check "engine client: external progress and diagnostics folded in"
    (!st.busy && st.progressLine.isNone && st.lastError.isNone &&
     ds.map (·.message) == #["bad"]) s!"{repr st} {ds.map (·.message)}"
  check "engine client: external label names the pid"
    (st.label.startsWith "lean --server (pid " && (pidOf st.label).isSome) st.label
  let (g, ms) ← timed (eng.goalsAt ⟨0, 0⟩)
  check "engine client: external goal request times out after the goal timeout"
    (g.isNone && ms ≥ 280 && ms < 3000) s!"{ms} ms"
  let (_, ms) ← timed eng.shutdown
  let _ ← waitFor 2000 (return (← logLines log).contains "bye")
  let lines ← logLines log
  check "engine client: external messages, ids and their order"
    (lines == ["initialize 0", "initialized", "textDocument/didOpen",
      "textDocument/waitForDiagnostics 1", "response r1 null", "$/lean/plainGoal 2", "$/cancelRequest",
      "shutdown 3", "exit", "bye"]) s!"{lines}"
  check "engine client: external orderly shutdown needs no kill" (ms < 1500) s!"{ms} ms"
  -- a server that ignores `exit`: killed once the exit wait is over
  let log2 := dir / "lsp2.log"
  let eng2 ← External.create (cwd := some dir) (serverArgs := #[log2.toString, "noexit"])
    (goalTimeoutMs := 300) (leanCmd := fake)
  let pid? := pidOf (← eng2.status).label
  let (_, ms) ← timed eng2.shutdown
  let gone ← match pid? with
    | some pid => waitFor 2000 (return !(← running pid))
    | none => pure false
  check "engine client: external shutdown kills a server that does not exit, after the wait"
    (ms ≥ 1900 && ms < 6000 && gone && (← logLines log2).getLast? == some "exit")
    s!"{ms} ms gone={gone} {← logLines log2}"
  -- a server that dies at once
  let dead ← writeSh dir "dead-lean" "echo boom >&2\nsleep 0.2\nexit 3"
  let eng3 ← External.create (cwd := some dir) (goalTimeoutMs := 300) (leanCmd := dead)
  let st ← eng3.status
  check "engine client: external dead server reported with its exit code and stderr"
    (st.lastError == some "initialize failed: lean --server exited (exit code 3): boom" &&
     !st.busy) s!"{st.lastError}"
  eng3.openDoc doc "theorem t : True := trivial\n"
  let (g, ms) ← timed (eng3.goalsAt ⟨0, 0⟩)
  check "engine client: external request to a dead server waits for its timeout"
    (g.isNone && ms ≥ 280) s!"{ms} ms"
  eng3.shutdown

/-! ## Supervised (the worker) -/

def supervisedTests (check : Check) (dir : System.FilePath) : IO Unit := do
  let fake ← writePy dir "fake-worker" fakeWorkerPy
  let log := dir / "worker.log"
  let eng ← Supervised.create fake #[log.toString, "normal"] 300
  eng.openDoc (dir / "B.lean") "def x := 1\n"
  let idle ← eng.waitIdle 5000
  check "engine client: supervised waitIdle answered" idle ""
  let st ← eng.status
  check "engine client: supervised label names the pid"
    (st.label.startsWith "supervised (pid " && (pidOf st.label).isSome) st.label
  let (g, ms) ← timed (eng.goalsAt ⟨0, 0⟩)
  -- the query timeout: two goal timeouts and the round trip
  check "engine client: supervised goal request times out after the query timeout"
    (g.isNone && ms ≥ 2500 && ms < 6000) s!"{ms} ms"
  let (_, ms) ← timed eng.shutdown
  let _ ← waitFor 2000 (return (← logLines log).contains "bye")
  let lines ← logLines log
  check "engine client: supervised requests, ids and their order (no cancel)"
    (lines == ["openDoc 1", "waitIdle 2", "goalsAt 3", "shutdown 4", "bye"]) s!"{lines}"
  check "engine client: supervised orderly shutdown needs no kill" (ms < 1500) s!"{ms} ms"
  -- a worker that answers `shutdown` but does not exit: killed after the wait
  let log2 := dir / "worker2.log"
  let eng2 ← Supervised.create fake #[log2.toString, "noexit"] 300
  let pid? := pidOf (← eng2.status).label
  let (_, ms) ← timed eng2.shutdown
  let gone ← match pid? with
    | some pid => waitFor 2000 (return !(← running pid))
    | none => pure false
  check "engine client: supervised shutdown kills a worker that does not exit, after the wait"
    (ms ≥ 1900 && ms < 6000 && gone) s!"{ms} ms gone={gone} {← logLines log2}"
  -- a worker that dies at once
  let dead ← writeSh dir "dead-worker" "echo boom >&2\nexit 3"
  let eng3 ← Supervised.create dead #[] 300
  let _ ← waitFor 5000 (return (← eng3.status).lastError.isSome)
  let st ← eng3.status
  check "engine client: supervised dead worker reported with its exit code and stderr"
    (st.lastError == some "worker exited (exit code 3): boom" && !st.busy &&
     st.progressLine.isNone) s!"{st.lastError}"
  let (g, ms) ← timed (eng3.goalsAt ⟨0, 0⟩)
  check "engine client: supervised request to a dead worker answers at once"
    (g.isNone && ms < 500) s!"{ms} ms"
  eng3.shutdown
  -- a worker that reports a stack overflow: the report replaces the backtrace
  let ovf ← writeSh dir "ovf-worker"
    "echo 'Stack overflow detected. Aborting.' >&2\necho 'frame 1' >&2\nexit 134"
  let eng4 ← Supervised.create ovf #[] 300
  let _ ← waitFor 5000 (return (← eng4.status).lastError.isSome)
  let st ← eng4.status
  check "engine client: supervised stack overflow reported as such"
    (st.lastError == some "worker exited: stack overflow (exit code 134)") s!"{st.lastError}"
  eng4.shutdown

/-- Every check of this file. -/
def run (check : Check) : IO Unit :=
  withTempDir fun dir => do
    externalTests check dir
    supervisedTests check dir

end LeanTests.R6B3Client
