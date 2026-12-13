/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Beam
import Ideil.Engine.External.Nav
import Ideil.Project.Engines
import LeanTests.Support.Check
import LeanTests.Support.Permits
import LeanTests.EngineClient

/-!
# Navigation over the external engine

The quick checks (`run`, in `ideil-engine-test`, also `--external`):

* the answers of Lean's server as the engine's types: locations (`Location`, `LocationLink`), the
  hover's markdown, completion items (kinds, both edit shapes), semantic tokens through the
  server's legend, a `WorkspaceEdit`'s edits for one document;
* Beam's: removed marks from `goalsAfter`, `Try this` suggestions, the scratchpad's commands, the
  `sorry`s of `todo`;
* against a fake server that lacks `textDocument/hover`: the first hover switches the feature off
  with one note and the unavailable error; the next throws at once without asking; Go to
  Definition still asks and answers.

`ideil-engine-test --external-nav FILE [options]` (`probe`): the requests against a real server
on a project copy, run by the engine suite's lanes on the `beam436`, `oldtc` (4.34.1) and
`oldtc48` (4.8.0) fixtures (`tests/engine/run.sh`). Each option is one check, printed as
`PASS <name>` or `FAIL <name>: <detail>`; `SKIP` when the server lacks the request (the decision
file lists which):

* `--hover L:C TEXT`: the hover at the position contains `TEXT`;
* `--def L:C FILE:LINE`: a definition target in a file named `FILE` at line `LINE` (zero-based);
* `--refs L:C N FILE`: at least `N` references, one of them in a file named `FILE`;
* `--complete PREFIX LABEL`: `PREFIX` typed on a new last line, the completion there lists
  `LABEL`;
* `--rename L:C NEW N`: `N` in-file edits to `NEW`;
* `--tokens`: semantic tokens, keywords among them;
* `--actions L:C TITLE`: a code action whose title contains `TITLE` on the line up to `L:C`;
* `--goals-removed L:C`: Beam's structured goals at the position marked removed;
* `--scratch TEXT WANT`: the scratchpad's answer contains `WANT`;
* `--exact L:C WANT`: the code actions for the empty range at a `sorry` (Beam runs `exact?` there)
  hold an edit titled with `WANT`;
* `--no-scratch`: the scratchpad says it needs lean-beam (the plain route);
* `--no-goals L:C`: no structured goals at the position (the plain route), the plain goals there;
* `--lacks-rename L:C`: the server answers rename with "method not found": the error names it, the
  second request gives the same at once, and one note says so;
* `--unavailable-ok`: a request the server lacks is reported (unavailable error) and counted as
  `SKIP`, not as a failure.
-/

namespace LeanTests.ExternalNav

open Lean Ideil.Engine LeanTests.Support

/-! ## Quick checks -/

/-- The converters of `Ideil.Engine.External.Nav` on answers Lean's server sends. -/
def converters (check : Check) : IO Unit := do
  let r (l c l' c' : Nat) : Json :=
    json% {start: {line: $l, character: $c}, «end»: {line: $l', character: $c'}}
  let loc := json% {uri: "file:///w/A.lean", range: $(r 1 2 1 5)}
  let link := json% {targetUri: "file:///w/B.lean", targetRange: $(r 3 0 5 1),
                     targetSelectionRange: $(r 3 4 3 8)}
  let raw := External.Nav.rawLocations
  check "external nav: a Location, LocationLinks, an array, null"
    ((raw loc).map (·.1) == #["file:///w/A.lean"] &&
     (raw (Json.arr #[link, loc])).map (·.1) == #["file:///w/B.lean", "file:///w/A.lean"] &&
     ((raw link)[0]?.map fun (_, a, b) => (a.start.line, b.start.character)) == some (3, 4) &&
     (raw .null).isEmpty) ""
  -- Lean's hover: the signature block, a rule, the docstring, the import line
  let md := "```lean\ndouble (n : Nat) : Nat\n```\n***\nTwice a natural number.\n***\n" ++
    "*import Beam436.Basic*"
  let text := "def quadruple (n : Nat) : Nat := double (double n)\n".toFileMap
  let h := External.Nav.hoverOfJson text ⟨0, 34⟩
    (json% {contents: {kind: "markdown", value: $md}, range: $(r 0 33 0 39)})
  check "external nav: the hover's signature, docstring and range"
    (h.any fun h => h.signature == "double (n : Nat) : Nat" &&
      (h.doc.splitOn "Twice a natural number.").length > 1 && h.range == ⟨⟨0, 33⟩, ⟨0, 39⟩⟩)
    s!"{repr h}"
  check "external nav: an empty hover is none"
    ((External.Nav.hoverOfJson text ⟨0, 0⟩ .null).isNone &&
     (External.Nav.hoverOfJson text ⟨0, 0⟩
       (json% {contents: {kind: "markdown", value: ""}})).isNone) ""
  -- completion items: Lean sends theorems as `event` (23); both edit shapes
  let i1 := External.Nav.completionItemOf? (json% {label: "double_add", kind: 23, data: [1]})
  let i2 := External.Nav.completionItemOf? (json% {label: "succ", kind: 3,
    textEdit: {newText: "succ", insert: $(r 0 5 0 7), replace: $(r 0 5 0 9)}})
  let i3 := External.Nav.completionItemOf? (json% {label: "x", textEdit: {newText: "y",
    range: $(r 0 1 0 2)}})
  check "external nav: completion kinds and edits"
    ((i1.map fun (i, e) => (Embedded.completionKindOf i == .theorem, e.isNone)) == some (true, true)
     && (i2.bind (·.2)).map (fun (rg, t) => (rg.end.character, t)) == some (9, "succ")
     && (i3.bind (·.2)).map (·.2) == some "y" && (External.Nav.completionItemOf? .null).isNone) ""
  check "external nav: a completion list or a plain array"
    ((External.Nav.completionItemsOf (json% {isIncomplete: true, items: [{label: "a"}]})).2 &&
     (External.Nav.completionItemsOf (Json.arr #[json% {label: "a"}])).1.size == 1) ""
  -- semantic tokens: a server legend in another order than 4.36's
  let names := Lsp.SemanticTokenType.names
  let legend := #["function", "keyword", "noSuchType"]
  let data := External.Nav.remapTypes legend #[0, 0, 3, 1, 0, 0, 4, 3, 0, 0, 0, 2, 1, 2, 0]
  check "external nav: token types through the server's legend"
    (data[3]? == names.idxOf? "keyword" && data[8]? == names.idxOf? "function" &&
     data[13]? == some names.size) s!"{data}"
  let toks := Embedded.decodeTokens "def f := 1\n".toFileMap data
  check "external nav: decoded tokens (keyword, function, other)"
    (toks.map (·.kind) == #[.keyword, .function, .other]) s!"{repr toks}"
  -- a rename's WorkspaceEdit: this document's edits only, descending
  let we : Lsp.WorkspaceEdit := match fromJson? (json% {changes: {
      "file:///w/A.lean": [{range: $(r 0 4 0 7), newText: "bar"}, {range: $(r 2 1 2 4),
        newText: "bar"}],
      "file:///w/B.lean": [{range: $(r 0 0 0 3), newText: "bar"}]}}) with
    | .ok w => w
    | .error _ => ({ changes? := none } : Lsp.WorkspaceEdit)
  let raw := "def foo := 1\n\n foo\n"
  let ef (w : Lsp.WorkspaceEdit) := External.Nav.editsFor "file:///w/A.lean" raw.toFileMap raw w
  let es := (ef we).getD #[]
  check "external nav: a rename's edits in this document, last first"
    (es.map (·.range.start.line) == #[2, 0] && es.all (·.newText == "bar")) s!"{repr es}"
  let weOf (j : Json) : Lsp.WorkspaceEdit := match fromJson? j with
    | .ok w => w
    | .error _ => ({ changes? := none } : Lsp.WorkspaceEdit)
  -- the same edit in `changes` and `documentChanges` is applied once
  let both := weOf (json% {changes: {"file:///w/A.lean": [{range: $(r 0 4 0 7), newText: "bar"}]},
    documentChanges: [{textDocument: {uri: "file:///w/A.lean", version: 1},
                       edits: [{range: $(r 0 4 0 7), newText: "bar"}]}]})
  check "external nav: a rename edit sent in both fields is applied once"
    ((ef both).map (·.size) == some 1) s!"{repr (ef both)}"
  let past := weOf (json% {changes: {"file:///w/A.lean": [{range: $(r 7 0 7 3), newText: "bar"}]}})
  let wide := weOf (json% {changes: {"file:///w/A.lean": [{range: $(r 0 4 0 40), newText: "x"}]}})
  let over := weOf (json% {changes: {"file:///w/A.lean": [{range: $(r 0 4 0 7), newText: "a"},
    {range: $(r 0 5 0 9), newText: "b"}]}})
  check "external nav: rename edits outside the text or overlapping are refused, not clamped"
    ((ef past).isNone && (ef wide).isNone && (ef over).isNone) ""
  let lp : Lsp.Position := ⟨2, 3⟩
  check "external nav: a completion edit only on the request's line, around its position"
    (External.Nav.completionEditFits raw lp ⟨⟨2, 1⟩, ⟨2, 4⟩⟩ &&
     !External.Nav.completionEditFits raw lp ⟨⟨0, 0⟩, ⟨2, 4⟩⟩ &&
     !External.Nav.completionEditFits raw lp ⟨⟨2, 0⟩, ⟨2, 2⟩⟩ &&
     !External.Nav.completionEditFits raw lp ⟨⟨2, 1⟩, ⟨2, 30⟩⟩) ""
  check "external nav: a range in the text: within a line, or just past the last line"
    (External.Nav.lspRangeIn raw ⟨⟨2, 1⟩, ⟨2, 4⟩⟩ && External.Nav.lspRangeIn raw ⟨⟨3, 0⟩, ⟨3, 0⟩⟩ &&
     !External.Nav.lspRangeIn raw ⟨⟨2, 5⟩, ⟨2, 1⟩⟩ &&
     !External.Nav.lspRangeIn raw ⟨⟨1, 0⟩, ⟨1, 1⟩⟩) ""
  check "external nav: the unavailable error carries its message"
    (External.Limits.unavailableText? (External.Limits.unavailable "Hover: no") == some "Hover: no"
     && (External.Limits.unavailableText? (IO.userError "other")).isNone) ""

/-- Beam's extras: removed marks, suggestions, scratch commands, `todo`'s `sorry`s. -/
def beamExtras (check : Check) : IO Unit := do
  let g (n : Option String) (hs : Array (Array String)) (t : String) : Goal :=
    { userName? := n, hyps := hs.map fun ns => { names := ns, type := "Nat" }, type := t }
  let before := #[g none #[#["a", "b"], #["h"]] "a = b"]
  check "Beam goals: a tactic that closes the goal marks it removed"
    ((Beam.markRemoved before #[]).all (·.isRemoved)) ""
  let m := Beam.markRemoved before #[g none #[#["a", "b"]] "a = b"]
  check "Beam goals: a hypothesis gone after the tactic is marked removed"
    (m.map (·.hyps.map (·.isRemoved)) == #[#[false, true]] && !(m.any (·.isRemoved))) s!"{repr m}"
  let sug := Beam.suggestionsOf #[(.info, "Try this: exact Nat.lt_add_of_pos h"),
    (.info, "Try these:\n• [apply] exact foo\n• exact bar"), (.error, "omega failed"),
    (.info, "Try this:\n  [apply] exact Nat.add_pos_right n h")]
  check "Beam runAt: the Try this suggestions"
    (sug == #["exact Nat.lt_add_of_pos h", "exact foo", "exact bar", "exact Nat.add_pos_right n h"])
    s!"{sug}"
  let cmds := Beam.scratchCommands "\n#eval 1\n-- a note\ndef x :=\n  2\n#check x\n"
  check "Beam scratch: one command per top-level line, continuations kept"
    (cmds == #[(1, "#eval 1\n-- a note"), (3, "def x :=\n  2"), (5, "#check x")]) s!"{cmds}"
  let todo := json% {items: [
    {kind: "sorry", range: {start: {line: 9, character: 2}, «end»: {line: 9, character: 7}},
     runAtPosition: {line: 9, character: 2}},
    {kind: "diagnostic", range: {start: {line: 1, character: 0}, «end»: {line: 1, character: 1}}}]}
  let text := String.join (List.replicate 12 "  sorry\n") |>.toFileMap
  let ss := Beam.sorrySitesOfJson text todo
  check "Beam todo: the sorry items"
    (ss.map (·.range) == #[⟨⟨9, 2⟩, ⟨9, 7⟩⟩] && ss.map (·.runAt) == #[⟨9, 2⟩]) s!"{repr ss}"

/-- A fake server without `textDocument/hover` (it answers "method not found"), with one
definition. Each request is logged as `<method>`. -/
def fakeNoHoverPy : String := "import sys, json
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
    elif meth == 'textDocument/hover':
        send({'jsonrpc': '2.0', 'id': m['id'],
              'error': {'code': -32601, 'message': 'No request handler found'}})
    elif meth == 'textDocument/definition':
        r = {'start': {'line': 0, 'character': 4}, 'end': {'line': 0, 'character': 5}}
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': [{'uri': uri, 'range': r}]})
    elif meth == 'shutdown':
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': None})
    elif meth == 'exit':
        sys.exit(0)
    elif 'id' in m:
        send({'jsonrpc': '2.0', 'id': m['id'], 'result': None})
"

/-- Against `fakeNoHoverPy`: a feature the server lacks is switched off once, with one note. -/
def switchedOff (check : Check) : IO Unit := do
  let dir ← Ideil.Rt.IO.createTempDir
  try
    let fake ← LeanTests.EngineClient.writePy dir "fake-no-hover" fakeNoHoverPy
    let log := dir / "lsp.log"
    let a := dir / "A.lean"
    IO.FS.writeFile a "def a := 1\n"
    let st ← External.start
      { gate := LeanTests.Support.permit .engine,
        cwd := some dir, serverArgs := #[log.toString], goalTimeoutMs := 2000,
        leanCmd := fake, toolchain := "v4.0.0" }
    let eng := External.Nav.extend st (External.engineOf st)
    eng.openDoc a "def a := 1\n"
    let attempt : IO String := do
      try discard <| eng.hoverAt ⟨0, 4⟩; pure "answered"
      catch e => pure ((External.Limits.unavailableText? e).getD s!"other: {e}")
    let first ← attempt
    let note1 := (← eng.status).note?
    let note2 := (← eng.status).note?
    let second ← attempt
    let defs ← eng.definitionAt ⟨0, 4⟩
    eng.shutdown
    let hovers := (← LeanTests.EngineClient.logLines log).filter (· == "textDocument/hover")
    let want :=
      "Hover is not available on Lean v4.0.0: its server does not answer textDocument/hover"
    check "external nav: a request the server lacks switches its feature off, with its message"
      (first == want && second == want) s!"{first} / {second}"
    check "external nav: one note for the message line, and the server is not asked again"
      (note1 == some want && note2.isNone && hovers.length == 1) s!"{note1} {note2} {hovers}"
    check "external nav: the other requests still answer"
      (defs.map (·.selection) == #[⟨⟨0, 4⟩, ⟨0, 5⟩⟩] && defs.all (·.path == a)) s!"{repr defs}"
  finally
    discard <| (Ideil.Rt.IO.removeAll dir).toBaseIO

/-- Every quick check of this module. -/
def run (check : Check) : IO Unit := do
  converters check
  beamExtras check
  switchedOff check

/-! ## Against a real server -/

/-- `L:C` as a position. -/
def posOf? (s : String) : Option Pos :=
  match s.splitOn ":" with
  | [l, c] => do return ⟨← l.toNat?, ← c.toNat?⟩
  | _ => none

/-- Whether `s` contains `t`. -/
def has (s t : String) : Bool := (s.splitOn t).length > 1

/-- The probe (module docstring); the exit code is 1 when a check failed. -/
partial def probe (args : List String) : IO UInt32 := do
  let file :: rest := args | IO.eprintln "external-nav: FILE [checks]"; return 2
  let file : System.FilePath := file
  let passed ← IO.mkRef 0
  let failed ← IO.mkRef 0
  let skipped ← IO.mkRef 0
  let unavailableOk := rest.contains "--unavailable-ok"
  let check (name : String) (ok : Bool) (detail : String := "") : IO Unit := do
    if ok then passed.modify (· + 1); IO.println s!"PASS {name}"
    else failed.modify (· + 1); IO.println s!"FAIL {name}: {detail}"
  let tag := s!"[{file.fileName.getD ""}]"
  let text ← IO.FS.readFile file
  let (eng, info) ← Ideil.Project.createExternal (← LeanTests.Support.permit .engine)
    file (goalTimeoutMs := 20000)
  let route := (info.route?.map (·.name)).getD "none"
  IO.println s!"route {route}"
  eng.openDoc file text
  let idle ← eng.waitIdle 300000
  check s!"{tag} checked" idle s!"{(← eng.status).lastError}"
  -- one check; an unavailable request is SKIP (with --unavailable-ok) or FAIL
  let run (name : String) (body : IO (Bool × String)) : IO Unit := do
    let t0 ← IO.monoMsNow
    try
      let (ok, d) ← body
      check s!"{tag} {name} ({(← IO.monoMsNow) - t0} ms)" ok d
    catch e =>
      match External.Limits.unavailableText? e with
      | some why =>
        if unavailableOk then skipped.modify (· + 1); IO.println s!"SKIP {tag} {name}: {why}"
        else check s!"{tag} {name}" false why
      | none => check s!"{tag} {name}" false s!"exception {e}"
  let rec go : List String → IO Unit
    | "--hover" :: p :: want :: more => do
      let some pos := posOf? p | check s!"bad position {p}" false
      run s!"hover at {p}" do
        let h ← eng.hoverAt pos
        let txt := (h.map fun h => h.signature ++ "\n" ++ h.doc).getD ""
        pure (has txt want, txt)
      go more
    | "--def" :: p :: target :: more => do
      let some pos := posOf? p | check s!"bad position {p}" false
      let (f, ln) := match target.splitOn ":" with
        | [f, l] => (f, l.toNat?.getD 0)
        | _ => (target, 0)
      run s!"definition at {p}" do
        let ls ← eng.definitionAt pos
        pure (ls.any fun l => l.path.fileName == some f && l.selection.start.line == ln,
          s!"{ls.map fun l => (l.path, l.selection.start)}")
      go more
    | "--refs" :: p :: n :: f :: more => do
      let some pos := posOf? p | check s!"bad position {p}" false
      run s!"references at {p}" do
        let inFile ← eng.referencesAt pos
        let all := (← eng.projectReferencesAt pos).getD #[]
        let files := all.map fun l => (l.path.fileName.getD "")
        pure (all.size ≥ n.toNat!.min 1000 && files.contains f && !inFile.isEmpty,
          s!"{all.size} in {files.toList.eraseDups}, {inFile.size} in this file")
      go more
    | "--complete" :: pre :: label :: more => do
      run s!"completion after {pre}" do
        let t := text.trimAsciiEnd.toString ++ "\n\n" ++ pre
        eng.update 1 t
        discard <| eng.waitIdle 120000
        let lines := t.splitOn "\n"
        let pos : Pos := ⟨lines.length - 1, (lines.getLastD "").length⟩
        let c ← eng.completionsAt pos 200 20
        eng.update 2 text
        discard <| eng.waitIdle 120000
        let labels := ((c.map (·.items)).getD #[]).map (·.label)
        let typed := ((c.map (·.items)).getD #[]).filter (·.detail?.isSome)
        pure (labels.contains label && !typed.isEmpty,
          s!"{labels.extract 0 10} ({typed.size} with a type)")
      go more
    | "--rename" :: p :: new :: n :: more => do
      let some pos := posOf? p | check s!"bad position {p}" false
      run s!"rename at {p} to {new}" do
        let es ← eng.renameAt pos new
        pure ((es.map (·.size)) == some n.toNat! && (es.getD #[]).all (·.newText == new),
          s!"{repr es}")
      go more
    | "--tokens" :: more => do
      run "semantic tokens" do
        let t ← eng.semanticTokens
        let kinds := ((t.map (·.tokens)).getD #[]).map (·.kind)
        pure (kinds.contains .keyword, s!"{kinds.size} tokens")
      go more
    | "--actions" :: p :: title :: more => do
      let some pos := posOf? p | check s!"bad position {p}" false
      run s!"code actions on line {pos.line}" do
        let cas ← eng.codeActionsAt ⟨⟨pos.line, 0⟩, pos⟩
        pure (cas.any (has ·.title title), s!"{cas.map (·.title)}")
      go more
    | "--goals-removed" :: p :: more => do
      let some pos := posOf? p | check s!"bad position {p}" false
      run s!"structured goals at {p}, removed by the tactic" do
        let g ← eng.goalsStructuredAt pos
        pure (g.any fun g => !g.goals.isEmpty && g.goals.all (·.isRemoved), s!"{repr g}")
      go more
    | "--scratch" :: t :: want :: more => do
      run s!"scratchpad {t}" do
        let ds ← eng.evalScratch t
        pure (ds.any (has ·.message want), s!"{ds.map (·.message)}")
      go more
    | "--exact" :: p :: want :: more => do
      let some pos := posOf? p | check s!"bad position {p}" false
      run s!"Try exact? at {p}" do
        let cas ← eng.codeActionsAt ⟨pos, pos⟩
        pure (cas.any fun a => has a.title want && !a.edits.isEmpty, s!"{repr cas}")
      go more
    | "--no-scratch" :: more => do
      let got ← try discard <| eng.evalScratch "#eval 1"; pure none
        catch e => pure (External.Limits.unavailableText? e)
      check s!"{tag} the scratchpad says what it needs" (got.any (has · "lean-beam")) s!"{got}"
      go more
    | "--no-goals" :: p :: more => do
      let some pos := posOf? p | check s!"bad position {p}" false
      let g ← eng.goalsStructuredAt pos
      let plain ← eng.goalsAt pos
      check s!"{tag} no structured goals at {p}: the plain goals instead"
        (g.isNone && plain.any (!·.goals.isEmpty)) s!"{repr g} {repr plain}"
      go more
    | "--lacks-rename" :: p :: more => do
      let some pos := posOf? p | check s!"bad position {p}" false
      let attempt : IO (Option String × Nat) := do
        let t0 ← IO.monoMsNow
        let w ← try discard <| eng.renameAt pos "renamed"; pure none
          catch e => pure (External.Limits.unavailableText? e)
        return (w, (← IO.monoMsNow) - t0)
      let (w1, _) ← attempt
      let note ← (← eng.status).note?.getDM (pure "")
      let (w2, ms2) ← attempt
      let ok := w1.any (has · "textDocument/rename") && w2 == w1 && has note "Rename is not"
      check s!"{tag} a server without rename: switched off once, with its message"
        ok s!"{w1} / {w2} ({ms2} ms) note {note}"
      go more
    | "--unavailable-ok" :: more => go more
    | x :: more => do check s!"unknown option {x}" false; go more
    | [] => pure ()
  go rest
  eng.shutdown
  let p ← passed.get
  let f ← failed.get
  IO.println s!"external-nav: {p} passed, {f} failed, {← skipped.get} skipped"
  return if f == 0 then 0 else 1

end LeanTests.ExternalNav
