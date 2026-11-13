/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.Engine.Client
import Ideil.Engine.Protocol
import LeanTests.Fuzz.Harness

/-!
# Fuzz targets: the streams from IDEiL's child processes

Lake, the worker and Lean's server run on an opened project and print what its code makes them
print; IDEiL reads their output as lines, LSP frames and worker messages.

* `line-cut`: `LineCut.find`, the line reader's search, answers as its definition says: the first
  newline within `maxLine + 1` bytes, else cut (`long`) or wait (`more`, nothing searched twice).
* `lsp-frames`: a stream of LSP messages (extra headers, any body bytes) read in reads of any size
  gives back every body, then the end; a body over the cap is refused before it is read; a stream
  cut short ends the reading.
* `worker-lines`: worker requests with any text in their strings survive `encodeLine` and
  `decodeLine`, and the encoded line holds no newline.
* `import-key`: the import header key is total on any text (nested comments, half-open
  comments, strings).
-/

namespace LeanTests.Fuzz.Streams

open LeanTests.Fuzz

/-- The definition `LineCut.find` implements, searched from `pos` byte by byte. -/
private def lineCutSpec (b : ByteArray) (pos maxLine : Nat) : Ideil.Rt.IO.LineCut := Id.run do
  let stop := min b.size (pos + maxLine + 1)
  for i in [pos:stop] do
    if b[i]! == 10 then return .line i
  return if b.size > pos + maxLine then .long else .more stop

/-- `LineCut.find` against its definition, with `scan` anywhere in the newline-free prefix. -/
private def lineCut : Target := .pure "line-cut"
  "Rt.IO.LineCut.find: the first newline within maxLine + 1 bytes, else long or more"
  (Gen.withParams 3 (Gen.bytesOver #[10, 10, 97, 98, 0, 13, 0xff] 60)) fun b => Reader.run b do
    let posB ← Reader.byte
    let scanB ← Reader.byte
    let maxLine ← Reader.below 20
    let s ← Reader.rest
    let pos := posB % (s.size + 1)
    -- the newline-free run from `pos`: `scan` may be anywhere in it (what an earlier call saw)
    let free := Id.run do
      let mut j := pos
      while j < s.size && s[j]! != 10 do j := j + 1
      return j
    let scan := pos + scanB % (free - pos + 1)
    let got := Ideil.Rt.IO.LineCut.find s pos scan maxLine
    let want := lineCutSpec s pos maxLine
    return expect (got == want) fun _ =>
      s!"pos {pos} scan {scan} maxLine {maxLine}: {repr got}, by definition {repr want}"

/-- A stream over `bytes` read as `readLspBody` reads one: `getLine` (a line with its `\n`, empty
at the end) and `read` (at most the asked size and at most the next of `sizes`, cycling). -/
private def streamOf (bytes : ByteArray) (sizes : Array Nat) :
    IO (IO String × (USize → IO ByteArray)) := do
  let pos ← IO.mkRef 0
  let k ← IO.mkRef 0
  let getLine : IO String := do
    let p ← pos.get
    let mut j := p
    while j < bytes.size && bytes[j]! != 10 do j := j + 1
    let e := min bytes.size (j + 1)
    pos.set e
    return text (bytes.extract p e)
  let read (n : USize) : IO ByteArray := do
    let p ← pos.get
    let i ← k.modifyGet fun i => (i, i + 1)
    let m := min n.toNat (max 1 (sizes.getD (i % max sizes.size 1) 1))
    let e := min bytes.size (p + m)
    pos.set e
    return bytes.extract p e
  return (getLine, read)

/-- Header lines LSP allows besides `Content-Length`. -/
private def extraHeaders : Array String :=
  #["", "Content-Type: application/vscode-jsonrpc; charset=utf-8\r\n", "X-A: 1\r\n",
    "  Content-Type: x  \r\n", "Content-Lengthy: 9\r\n"]

/-- One case of `lsp-frames`, read from an input: the bodies, the read sizes, a cap, the stream
of their frames and a place inside its last frame to cut it. -/
private structure LspCase where
  /-- The message bodies. -/
  parts : List ByteArray
  /-- The sizes the reads return, cycling. -/
  sizes : Array Nat
  /-- A cap on the body size. -/
  cap : Nat
  /-- The framed stream. -/
  stream : ByteArray
  /-- Where the last frame starts. -/
  lastStart : Nat
  /-- Where the stream is cut, inside its last frame. -/
  cut : Nat

/-- The case of input `b`. -/
private def lspCase (b : ByteArray) : LspCase := Reader.run b do
  let n := (← Reader.below 4) + 1
  let mut sizes := #[]
  for _ in [0:3] do sizes := sizes.push ((← Reader.below 40) + 1)
  let cap ← Reader.byte
  let cutAt ← Reader.byte
  let extra ← Reader.byte
  let body ← Reader.rest
  -- the bodies: the rest cut in `n` parts
  let parts := (List.range n).map fun i =>
    body.extract (i * body.size / n) ((i + 1) * body.size / n)
  let frame (p : ByteArray) (i : Nat) : ByteArray :=
    (extraHeaders[(extra + i) % extraHeaders.size]! ++ s!"Content-Length: {p.size}\r\n" ++
      extraHeaders[(extra / 5 + i) % extraHeaders.size]! ++ "\r\n").toUTF8 ++ p
  let stream := (parts.zipIdx.map fun (p, i) => frame p i).foldl (· ++ ·) .empty
  let lastStart := stream.size - (frame parts.getLast! (n - 1)).size
  let cut := stream.size - 1 - cutAt % (stream.size - lastStart)
  return { parts, sizes, cap, stream, lastStart, cut }

/-- Messages framed, read back in reads of any size. -/
private def lspFrames : Target := {
  name := "lsp-frames"
  doc := "Engine.readLspBody: framed bodies read back whole in reads of any size; caps; cut streams"
  gen := Gen.withParams 8 (Gen.bytesOver allBytes 200)
  check := fun b => do
    let { parts, sizes, cap, stream, cut, .. } := lspCase b
    let n := parts.length
    -- 1. the whole stream: every body, then the end
    let (gl, rd) ← streamOf stream sizes
    let mut got := #[]
    for _ in [0:n + 1] do
      match ← Ideil.Engine.Client.readLspBody gl rd with
      | some x => got := got.push x
      | none => break
    if got.toList.map (·.toList) != parts.map (·.toList) then
      return some s!"bodies {got.map (·.size)} vs {parts.map (·.size)}"
    -- 1b. the same through `FrameReader` over reads of those sizes
    let pos ← IO.mkRef 0
    let k ← IO.mkRef 0
    let fr ← Ideil.Engine.Client.FrameReader.new do
      let p ← pos.get
      let i ← k.modifyGet fun i => (i, i + 1)
      let e := min stream.size (p + max 1 (sizes.getD (i % max sizes.size 1) 1))
      pos.set e
      return stream.extract p e
    let mut got2 := #[]
    for _ in [0:n + 1] do
      match ← fr.next with
      | some x => got2 := got2.push x
      | none => break
    if got2.toList.map (·.toList) != parts.map (·.toList) then
      return some s!"FrameReader bodies {got2.map (·.size)} vs {parts.map (·.size)}"
    -- 2. a cap below the first body: refused before its body is read
    let first := parts.headD .empty
    if cap < first.size then
      let (gl, rd) ← streamOf stream sizes
      match ← (Ideil.Engine.Client.readLspBody gl rd cap).toBaseIO with
      | .ok _ => return some s!"a body of {first.size} bytes over a cap of {cap} was read"
      | .error _ => pure ()
    -- 3. the stream cut short inside the last frame: the bodies before it, then the end
    let (gl, rd) ← streamOf (stream.extract 0 cut) sizes
    let mut seen := 0
    for _ in [0:n + 1] do
      match ← (Ideil.Engine.Client.readLspBody gl rd).toBaseIO with
      | .ok (some _) => seen := seen + 1
      | .ok none => break
      | .error e => return some s!"a stream cut at {cut} of {stream.size} threw {e}"
    -- (a cut between the blank line's `\r` and `\n` before an empty body still reads it)
    return expect (seen < n || parts.getLast!.size == 0) fun _ =>
      s!"all {n} bodies read from a stream cut at {cut}" }

/-- Text for the worker's strings: quotes, escapes, controls, newlines, non-ASCII, lone
surrogate escapes in the JSON sense. -/
private def jsonToks : Array String :=
  chars "a\"\\/\n\r\t{}[]:,0 " ++ #["\x00", "\x1f", "\x7f", "é", "😀", " ", "\\u0000", "\\ud800",
    "null", "true"]

/-- Worker requests survive the line encoding. -/
private def workerLines : Target := .pure "worker-lines"
  "Engine.Protocol: decodeLine (encodeLine r) = r for requests with any strings; one line"
  (Gen.withParams 3 (Gen.tokens jsonToks 30)) fun b => Reader.run b do
    let k ← Reader.below 4
    let v ← Reader.byte
    let c ← Reader.byte
    let s := text (← Reader.rest)
    let r : Ideil.Engine.Protocol.Req := match k with
      | 0 => .openDoc ⟨s!"/tmp/{s}.lean"⟩ s
      | 1 => .update v s
      | 2 => .renameAt { line := v, col := c } s
      | _ => .evalScratch s
    let line := Ideil.Engine.Protocol.encodeLine r
    return firstFail [
      fun _ => expect (!line.contains '\n' && !line.contains '\r') fun _ => s!"line {line.quote}",
      fun _ => match (Ideil.Engine.Protocol.decodeLine line : Except String
          Ideil.Engine.Protocol.Req) with
        | .ok r' => expect (r' == r) fun _ => s!"decoded {repr r'}"
        | .error e => some s!"not decoded: {e}"]

/-- The header key on any text. -/
private def importKey : Target := .pure "import-key"
  "Engine.Protocol.importKey: total on any header text"
  (Gen.tokens (chars "/-!\n \"a.B" ++ #["/-", "-/", "--", "import ", "module", "public ",
    "prelude", "all", "/--", "\"/-\""]) 60) fun b =>
    let k := Ideil.Engine.Protocol.importKey (text b)
    expect (k.length ≤ b.size + 1) fun _ => s!"key {k.quote} longer than its text"

/-- This module's targets. -/
def targets : List Target := [lineCut, lspFrames, workerLines, importKey]

end LeanTests.Fuzz.Streams
