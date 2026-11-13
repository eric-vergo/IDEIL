/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Beam
import Ideil.Project.Engines
import Ideil.UI.EngineBridge
import LeanTests.Support.Check

/-!
# External engine: routing, framing, Beam's answers, trust

The quick checks of the LSP client that serves lean-beam and plain `lean --server`, run by
`ideil-engine-test`:

* framing: `readLspBody` ends (`none`) when the stream ends inside a header line, a line of blanks
  included (the row QA10-TR10-01 of `docs/qa/BUGS.md`); `FrameReader` refuses a header line over
  its cap and reads frames split across reads;
* routing: `Beam.leanVersion?`, `Beam.wants` and `Project.routeOf` over the table of
  `Ideil.Project.Engines` (own, Beam, plain, missing), and `Project.route` of a copy of the
  `beam436` fixture when its toolchain is installed;
* Beam's structured goals (`Beam.goalsOfJson?`) on the answer the probe of
  `docs/decisions/WP7-EN1-lean-beam.md` recorded;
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
  -- QA10-TR10-01: the stream ends on a line of blanks without its newline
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
  -- two frames in one read, then the second after the first
  let fr ← Client.FrameReader.new (← source ["Content-Length: 1\r\n\r\naContent-Length: 2\r\n\r\nbc".toUTF8])
  let a ← fr.next
  let b ← fr.next
  let c ← fr.next
  check "external framing: two frames in one read, then the end"
    (a.map String.fromUTF8! == some "a" && b.map String.fromUTF8! == some "bc" && c.isNone) ""

/-- Routing checks. -/
def routing (check : Check) : IO Unit := do
  check "external route: toolchain versions"
    (Beam.leanVersion? "leanprover/lean4:v4.36.0-rc2" == some (4, 36, 0) &&
     Beam.leanVersion? "v4.34.1" == some (4, 34, 1) && Beam.leanVersion? "4.8.0" == some (4, 8, 0) &&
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
    (r none none none == .own && r (some "") none none == .own &&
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
    discard <| (IO.FS.removeDirAll tmp).toBaseIO

/-- The goals Beam's `$/lean/goalsPrev` answered on the fixture (EN1's transcript). -/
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

/-- The `lean --server` processes among `pid`'s descendants (`ps` of each). -/
private def leanChildren (pid : Nat) : IO (Array String) := do
  let mut out := #[]
  for p in ← Ideil.Rt.IO.descendants pid do
    if let some o ← Ideil.Rt.IO.run { cmd := "ps", args := #["-o", "command=", "-p", toString p] }
        (some 2000) then
      let c := o.stdout.trimAscii.toString
      if (c.splitOn "lean --server").length > 1 then out := out.push c
  return out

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
    let thrown ← try
        discard <| Ideil.UI.EngineBridge.createEngine {} .external file
        pure ""
      catch e => pure (toString e)
    IO.sleep 300
    let kids ← leanChildren (← IO.Process.getPID).toNat
    check "external trust: a restricted folder gets no server, and nothing is started"
      (thrown.contains "Restricted mode" && kids.isEmpty &&
       !(← (proj / ".lake").pathExists)) s!"{thrown} {kids}"
  finally
    Ideil.Project.Trust.override.set old
    discard <| (IO.FS.removeDirAll tmp).toBaseIO

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  framing check
  routing check
  beamGoals check
  trust check

end LeanTests.ExternalEngine
