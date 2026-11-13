/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Serve
import Ideil.Core.Url
import Ideil.UI.RunWebJump
import Ideil.UI.WebPolicy
import LeanTests.Fuzz.Harness

/-!
# Fuzz targets: the site server and web tabs

Any local process can send the site server a request, and any page in a web tab can send links
and events: these parsers read untrusted text.

* `url-roundtrip`: `percentDecode ∘ encodeSegment` is the identity, and `encodeSegment` writes
  only unreserved characters and `%XX`.
* `url-decoders`: the web tab's lenient `pctDecode` agrees with `percentDecode` wherever the
  latter accepts the text.
* `serve-resolve`: no request target resolves to a `..`, `.`, empty, `/`, `\` or NUL segment.
* `serve-range`: a satisfiable `Range` header is a span inside the file.
* `serve-request`: the request parser is total; `hostOk` admits only the two loopback names of
  the port; `stripToken` keeps a path below the token.
* `web-jump`: `lean:` / `ideil:` links and site pages: total, and a site page never leaves the
  site (no `..` part, not absolute).
* `web-gate`: over any sequence of presses and page requests, every allowed action follows an
  unused press of the last 2 s, a press allows one action, external opens are at most 3 in any
  10 s, and a jump right after a press is allowed.
* `web-location`: the toolbar's location of a page on IDEiL's own site is its path in the site,
  as it is or percent-decoded (never decoded into a control or direction-changing character);
  any other page shows its address.
-/

namespace LeanTests.Fuzz.Net

open Ideil.Project Ideil.UI
open LeanTests.Fuzz

/-- Text with every character class the encoders treat apart: unreserved, reserved, `%`, NUL,
backslash, multi-byte UTF-8. -/
private def urlToks : Array String :=
  chars "a/%. -~é€?#\\+&=:@!$'()*,;Z9" ++ #["😀", "\x00", "%2e", "%2F", "%25", "%00", "%e2%82",
    "%zz", "%", "%%"]

/-- Unreserved bytes and `%XX` only. -/
private def encodedOk (s : String) : Bool := Id.run do
  let cs := s.toList.toArray
  let hex (c : Char) := c.isDigit || ('A' ≤ c && c ≤ 'F')
  let mut i := 0
  while i < cs.size do
    let c := cs[i]!
    if c == '%' then
      if !(hex (cs.getD (i + 1) ' ') && hex (cs.getD (i + 2) ' ')) then return false
      i := i + 3
    else if c.isAlphanum && c.toNat < 128 || "-._~".contains c then i := i + 1
    else return false
  return true

/-- The round trip and the encoder's alphabet. -/
private def urlRoundtrip : Target := .pure "url-roundtrip"
  "percentDecode ∘ encodeSegment = id; encodeSegment writes unreserved bytes and %XX only"
  (Gen.tokens urlToks 30) fun b =>
    let s := text b
    let e := Serve.encodeSegment s
    firstFail [
      fun _ => expect (Ideil.Core.Url.percentDecode e == some s) fun _ => s!"decoded {e.quote}",
      fun _ => expect (encodedOk e) fun _ => s!"encoded as {e.quote}"]

/-- The two decoders agree where the strict one accepts the text. -/
private def urlDecoders : Target := .pure "url-decoders"
  "RunWebJump.pctDecode agrees with Url.percentDecode wherever the latter accepts the text"
  (Gen.tokens urlToks 30) fun b =>
    let s := text b
    match Ideil.Core.Url.percentDecode s with
    | some t => expect (RunWebJump.pctDecode s == t) fun _ =>
      s!"pctDecode {(RunWebJump.pctDecode s).quote}, percentDecode {t.quote}"
    | none => none

/-- No bad segment survives the request path's resolution. -/
private def serveResolve : Target := .pure "serve-resolve"
  "Serve.resolvePath: no `..`, `.`, empty, `/`, `\\` or NUL segment survives" (weight := 8)
  (Gen.tokens (chars "/./a" ++ #["..", "%2e", "%2E", "%2f", "%2F", "%5c", "%00", "%25", "?", "#",
    "\\", "%c0%ae", "%e2%80%ae", "%"]) 30) fun b =>
    let s := "/" ++ text b
    match Serve.resolvePath s with
    | .file segs | .dir segs _ =>
      expect (!segs.any fun x => x == ".." || x == "." || x.isEmpty || x.contains '/' ||
          x.contains '\\' || x.contains '\x00') fun _ => s!"segments {segs}"
    | _ => none

/-- A satisfiable range is inside the file. -/
private def serveRange : Target := .pure "serve-range"
  "Serve.parseRange: a satisfiable range is a span inside the file" (weight := 8)
  (Gen.withParams 1 (Gen.tokens (chars "0123456789- ,\t" ++ #["bytes=", "99999999999999999999"])
    12)) fun b => Reader.run b do
    let size ← Reader.byte
    let h := "bytes=" ++ text (← Reader.rest)
    return match Serve.parseRange h size with
      | some (some (a, c)) => expect (a ≤ c && c < size) fun _ => s!"span {a}-{c} of {size}"
      | _ => none

/-- Request heads: request lines, headers in any case, CR / LF, colons. -/
private def requestToks : Array String :=
  #["GET ", "HEAD ", "POST ", "/", "/tok/", "a", " HTTP/1.1", "HTTP/", "\r\n", "\r", "\n", ":",
    " ", "Host", "host: ", "HOST:", "127.0.0.1", "localhost", "LocalHost", ":8080", ":80", "8080",
    "Origin: ", "http://", "Range: ", "bytes=0-", "Sec-Fetch-Site: ", "cross-site", "null",
    "evil.example", ".", "\t", "\x00"]

/-- The request parser, the host check and the token prefix. -/
private def serveRequest : Target := .pure "serve-request"
  "Serve.parseRequest total; hostOk only the loopback names of the port; stripToken below it"
  (Gen.withParams 2 (Gen.tokens requestToks 40)) fun b => Reader.run b do
    let port := 8000 + (← Reader.below 200)
    let tokN ← Reader.below 3
    let head := text (← Reader.rest)
    let token := #["", "tok", "a.b"][tokN]!
    let r? := Serve.parseRequest head
    let host := (r?.bind (·.host?)).getD head
    let target := (r?.map (·.target)).getD head
    return firstFail [
      fun _ => expect (!Serve.hostOk port host ||
          host.toLower == s!"127.0.0.1:{port}" || host.toLower == s!"localhost:{port}")
        fun _ => s!"host {host.quote} admitted on {port}",
      fun _ => match Serve.stripToken token target with
        | some rest => expect (!token.isEmpty && (rest.isEmpty || rest.startsWith "/") &&
            target == "/" ++ token ++ rest) fun _ => s!"{target.quote} → {rest.quote}"
        | none => none]

/-- Links and site URLs. -/
private def jumpToks : Array String :=
  #["lean:", "LEAN:", "ideil:", "ideil:source/", "lean:source/", "lean:decl/", "lean://", "decl/",
    "source/", "a.lean", ":", "12", "3", "-", "4", "%2e", "%2E%2e", "%2f", "..", "/", "Nat.add",
    "%3A", "%", "%zz", "%e2", "#", "?", "http://127.0.0.1:9/t/", "index.html", " "]

/-- `parse?` and `sitePage?` on any URL. -/
private def webJump : Target := .pure "web-jump"
  "RunWebJump.parse? total; sitePage? never leaves the site (no `..` part, not absolute)"
  (Gen.tokens jumpToks 20) fun b =>
    let url := text b
    let base := "http://127.0.0.1:9/t/"
    let _ := RunWebJump.parse? url
    match RunWebJump.sitePage? base (base ++ url) with
    | some rel => expect (!rel.startsWith "/" && !(rel.splitOn "/").contains "..") fun _ =>
      s!"site page {rel.quote}"
    | none => none

/-- One step of a scripted page: a press, a jump or an external open, `dt` ms after the last. -/
private structure Ev where
  /-- 0: a press, 1: a jump, 2: an external open. -/
  kind : Nat
  /-- Milliseconds since the previous event. -/
  dt : Nat

/-- The events of an input: one per two bytes. -/
private def events (b : ByteArray) : Array Ev := Id.run do
  let mut out := #[]
  let mut i := 0
  while i + 1 < b.size do
    let k := b[i]!.toNat % 4
    let dt := #[0, 1, 300, 1999, 2000, 2001, 3000, 9999, 10000, 50][b[i + 1]!.toNat % 10]!
    out := out.push { kind := if k == 3 then 0 else k, dt }
    i := i + 2
  return out

/-- The gate over a sequence of events: the owner's rules hold at every step. -/
private def webGate : Target := .pure "web-gate"
  "WebGate: an action only after an unused press of the last 2 s, one per press, ≤ 3 opens in 10 s"
  (Gen.bytesOver allBytes 60) fun b => Id.run do
    let mut g : WebGate := {}
    let mut now := 0
    -- the independent record: the last press and whether an action used it; allowed opens
    let mut lastPress : Option Nat := none
    let mut used := false
    let mut opens : List Nat := []
    for e in events b do
      now := now + e.dt
      if e.kind == 0 then
        g := g.press now
        lastPress := some now
        used := false
        continue
      let a : WebAct := if e.kind == 1 then .jump else .openExternal
      let fresh := match lastPress with
        | some p => !used && p ≤ now && now ≤ p + WebGate.pressWindowMs
        | none => false
      let (v, g') := g.admit a now
      g := g'
      if v == .allow then
        if !fresh then return some s!"{repr a} at {now} allowed without an unused recent press"
        used := true
        if a == .openExternal then
          opens := now :: opens
          let inWindow := opens.filter (fun t => now < t + WebGate.openWindowMs)
          if inWindow.length > WebGate.openLimit then
            return some s!"{inWindow.length} opens within {WebGate.openWindowMs} ms at {now}"
      else
        if a == .jump && fresh then return some s!"a jump at {now} refused after a press"
        if v == .tooMany then used := true
    return none

/-- A control character or one that changes the direction of text (the bidirectional marks,
embeddings, overrides and isolates). -/
private def unsafeShown (c : Char) : Bool :=
  c.toNat < 0x20 || (0x7f ≤ c.toNat && c.toNat < 0xa0) || c == '\u061c' ||
    (0x200e ≤ c.toNat && c.toNat ≤ 0x200f) || (0x202a ≤ c.toNat && c.toNat ≤ 0x202e) ||
    (0x2066 ≤ c.toNat && c.toNat ≤ 0x2069)

/-- The toolbar's location: the site path on IDEiL's sites, the address elsewhere. The site path
is the address's rest as it is, or percent-decoded for display; a decoded path never shows a
control or direction-changing character that the address did not hold as it is. -/
private def webLocation : Target := .pure "web-location"
  "WebLocation.shown: on IDEiL's site its path in the site (raw or decoded), else the URL"
  (Gen.withParams 1 (Gen.tokens (chars "/a.#?%" ++ #["http://127.0.0.1:5/k", "http://127.0.0.1:5",
    "/k/", "index.html", "%2F", "https://x/", "%e2%80%ae", "%0a", "%20", "%c3%a9"]) 12)) fun b =>
    Reader.run b do
    let which ← Reader.below 3
    let url := text (← Reader.rest)
    let base := #["http://127.0.0.1:5/k/", "http://127.0.0.1:5/k", ""][which]!
    let s := WebLocation.shown url [base]
    let b := Ideil.Core.Path.withSlash base
    return if !base.isEmpty && (url ++ "/").startsWith b then
      let raw := if url.length < b.length then "/" else "/" ++ (url.drop b.length).toString
      expect (s == raw || (Ideil.Core.Url.percentDecode raw == some s &&
          !(s.any unsafeShown && !raw.any unsafeShown))) fun _ =>
        s!"shown {s.quote} for the site path {raw.quote}"
    else expect (s == url) fun _ => s!"shown {s.quote} for a foreign page"

/-- This module's targets. -/
def targets : List Target :=
  [urlRoundtrip, urlDecoders, serveResolve, serveRange, serveRequest, webJump, webGate, webLocation]

end LeanTests.Fuzz.Net
