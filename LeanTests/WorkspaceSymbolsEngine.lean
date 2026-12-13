/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.WorkspaceSymbols
import Ideil.Project.Engines
import Ideil.Engine.External.Nav
import LeanTests.Support.Check
import LeanTests.Support.Permits
import LeanTests.EngineClient
import Ideil.UI.FuzzyScore

/-!
# Go to Symbol in Workspace: the external engine and the index on a real project

Run from `LeanTests/Engine.lean`'s `main`.

The quick checks (`run`, in `ideil-engine-test`, also `--external`), against fake servers:

* a server that answers `workspace/symbol`: its `SymbolInformation`s become `WorkspaceSymbol`s
  in the server's order, positions in UTF-16 as the server gives them, paths spelled under the
  project root;
* a server that lacks it ("method not found"): the first search switches Go to Symbol in Workspace
  off with its message and one note; later searches say so at once without asking the server.

`ideil-engine-test --workspace-symbols ROOT [--want QUERY NAME FILE]… [QUERY]…` (`probe`): loads
the index of the built workspace at `ROOT` (`Ideil.Project.WorkspaceSymbols`) and prints the load
time, the numbers of modules, declarations, skipped and unbuilt modules; then for each query its
time and its first hits. `--want QUERY NAME FILE` checks that `NAME` is among the query's hits, in
a file whose path ends with `FILE`.

`ideil-engine-test --workspace-symbols-server FILE QUERY NAME FILE2` (`serverProbe`): opens `FILE`
on the external engine of its project (lean-beam or plain `lean --server`), waits until it is
checked and asks the server's `workspace/symbol` for `QUERY`; passes when `NAME` is among the
answers in a file whose name is `FILE2`. Both probes exit with 1 when a check failed.

`ideil-engine-test --fuzzy-score FILE` (`scoreProbe`): for each line `pattern<TAB>word` of `FILE`,
prints `Ideil.UI.FuzzyScore.score?` (`-` for no match), to compare the port with VS Code's own
`fuzzyScore` on the same lines.
-/

namespace LeanTests.WorkspaceSymbolsEngine

open Ideil.Engine Ideil.Project
open LeanTests.Support (Check)

/-- A fake server (its arguments: `--server`, the mode, the log file): `workspace/symbol` answered
with two declarations (mode `ok`) or with "method not found" (`lacks`). Each request is logged as
`<method>`. -/
def fakePy : String := "import sys, json
mode, log_path = sys.argv[2], sys.argv[3]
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
    elif meth == 'workspace/symbol' and mode == 'lacks':
        send({'jsonrpc': '2.0', 'id': m['id'],
              'error': {'code': -32601, 'message': 'No request handler found'}})
    elif meth == 'workspace/symbol':
        q = m['params']['query']
        r = lambda l, c: {'start': {'line': l, 'character': c},
                          'end': {'line': l, 'character': c + 3}}
        res = [{'name': q + 'Best', 'kind': 14, 'location': {'uri': uri, 'range': r(2, 7)}},
               {'name': q + 'Next', 'kind': 14, 'location': {'uri': uri, 'range': r(0, 4)}}]
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': res})
    elif meth == 'shutdown':
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': None})
    elif meth == 'exit':
        sys.exit(0)
    elif 'id' in m:
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': None})
"

/-- The external engine over the fake server in `mode`, in a fresh directory with file `A.lean`
open; `body` gets the engine, the file and the request log. -/
def withFake (mode : String) (body : Engine → System.FilePath → System.FilePath → IO Unit) :
    IO Unit := do
  let dir ← Ideil.Rt.IO.createTempDir
  try
    let fake ← LeanTests.EngineClient.writePy dir "fake-ws" fakePy
    let log := dir / "lsp.log"
    let a := dir / "A.lean"
    IO.FS.writeFile a "def a := 1\n"
    let st ← External.start
      { gate := LeanTests.Support.permit .engine,
        cwd := some dir, serverArgs := #[mode, log.toString],
        goalTimeoutMs := 2000, leanCmd := fake, toolchain := "v4.0.0" }
    let eng := External.Nav.extend st (External.engineOf st)
    eng.openDoc a "def a := 1\n"
    try body eng a log finally eng.shutdown
  finally
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

/-- The quick checks (module docstring). -/
def run (check : Check) : IO Unit := do
  withFake "ok" fun eng a _ => do
    let r ← eng.workspaceSymbols "foo"
    check "workspace symbols, external: the server's answer in its order, UTF-16 positions"
      ((r.map (·.map fun x => (x.name, x.path, x.line, x.character))) ==
        some #[("fooBest", a, 2, 7), ("fooNext", a, 0, 4)])
      s!"{repr r}"
  withFake "lacks" fun eng _ log => do
    let attempt : IO String := do
      try discard <| eng.workspaceSymbols "foo"; pure "answered"
      catch e => pure ((External.Limits.unavailableText? e).getD s!"other: {e}")
    let first ← attempt
    let note1 := (← eng.status).note?
    let note2 := (← eng.status).note?
    let second ← attempt
    let asked := (← LeanTests.EngineClient.logLines log).filter (· == "workspace/symbol")
    let want := "Go to Symbol in Workspace is not available on Lean v4.0.0: its server does \
      not answer workspace/symbol"
    check "workspace symbols, external: a server without the request switches the search off"
      (first == want && second == want) s!"{first} / {second}"
    check "workspace symbols, external: one note, and the server is not asked again"
      (note1 == some want && note2.isNone && asked.length == 1) s!"{note1} {note2} {asked}"
  -- the engines without an index of their own leave the search to the `.ilean` files
  let none? ← ({ openDoc := fun _ _ => pure (), update := fun _ _ => pure (),
                 status := return { busy := false, label := "", progressLine := none,
                                    lastError := none, finished := some 0 },
                 diagnostics := pure #[], goalsAt := fun _ => pure none,
                 waitIdle := fun _ => pure true, restart := pure (), shutdown := pure () } :
                Engine).workspaceSymbols "foo"
  check "workspace symbols: an engine without an index of its own answers none" none?.isNone ""

/-- The index probe (module docstring). -/
partial def probe (args : List String) : IO UInt32 := do
  let root :: rest := args | IO.eprintln "workspace-symbols: ROOT [queries]"; return 2
  let root : System.FilePath := root
  let t0 ← IO.monoMsNow
  let (ix, _) ← WorkspaceSymbols.get root
  let ms := (← IO.monoMsNow) - t0
  IO.println s!"load {ms} ms: {ix.files.size} modules, {ix.size} declarations, \
    {ix.skipped} skipped, {ix.unbuilt.size} unbuilt"
  let t1 ← IO.monoMsNow
  let (ix2, readAgain) ← WorkspaceSymbols.get root (refresh := true)
  IO.println s!"refresh {(← IO.monoMsNow) - t1} ms: {ix2.read} files read again \
    (changed: {readAgain})"
  if rest.contains "--unbuilt" then
    for m in ix.unbuilt do IO.println s!"unbuilt {m}"
  let failed ← IO.mkRef 0
  let rec go : List String → IO Unit
    | "--unbuilt" :: more => go more
    | "--want" :: q :: name :: file :: more => do
      let t ← IO.monoMsNow
      let hs := WorkspaceSymbols.query ix q
      let dt := (← IO.monoMsNow) - t
      let ok := hs.any fun h => h.name == name && h.path.toString.endsWith file
      if !ok then failed.modify (· + 1)
      IO.println s!"{if ok then "PASS" else "FAIL"} {q} ({dt} ms, {hs.size} hits): {name} in {file}"
      go more
    | q :: more => do
      let t ← IO.monoMsNow
      let hs := WorkspaceSymbols.query ix q
      let dt := (← IO.monoMsNow) - t
      IO.println s!"query {q}: {dt} ms, {hs.size} hits"
      for h in hs.extract 0 5 do
        IO.println s!"  {h.name}  {h.path}:{h.line + 1}"
      go more
    | [] => pure ()
  go rest
  return if (← failed.get) == 0 then 0 else 1

/-- The server probe (module docstring). -/
def serverProbe (args : List String) : IO UInt32 := do
  let [file, query, name, file2] := args
    | IO.eprintln "workspace-symbols-server: FILE QUERY NAME FILE2"; return 2
  let file : System.FilePath := file
  let (eng, info) ← Ideil.Project.createExternal (← LeanTests.Support.permit .engine)
    file (goalTimeoutMs := 20000)
  IO.println s!"route {(info.route?.map (·.name)).getD "none"}"
  eng.openDoc file (← IO.FS.readFile file)
  let idle ← eng.waitIdle 300000
  let t0 ← IO.monoMsNow
  let r ← try eng.workspaceSymbols query catch e => do
    IO.println s!"FAIL workspace symbols {query}: {e}"
    eng.shutdown
    return 1
  let ms := (← IO.monoMsNow) - t0
  eng.shutdown
  let xs := r.getD #[]
  let ok := idle && xs.any fun x => x.name == name && x.path.fileName == some file2
  let seen := if ok then "" else s!" — {xs.extract 0 5 |>.map (·.name)}"
  IO.println s!"{if ok then "PASS" else "FAIL"} workspace symbols {query} ({ms} ms, \
    {xs.size} answers): {name} in {file2}{seen}"
  return if ok then 0 else 1

/-- The score probe (module docstring). -/
def scoreProbe (args : List String) : IO UInt32 := do
  let [file] := args | IO.eprintln "fuzzy-score: FILE"; return 2
  for l in (← IO.FS.readFile file).splitOn "\n" do
    match l.splitOn "\t" with
    | [p, w] =>
      IO.println ((Ideil.UI.FuzzyScore.score? p w).map toString |>.getD "-")
    | _ => pure ()
  return 0

end LeanTests.WorkspaceSymbolsEngine
