import Ideil.Rt.Net
import Std.Data.HashMap

/-!
# In-process static site server (round 5 B8)

`Serve.listen root port?` serves the files under `root` (a built blueprint site,
`_out/site/html-multi`, or the bundled manual) on `http://127.0.0.1:<port>/` until `Server.stop`:
no child process (the round-4 `vbp build --serve` preview ran a server process tree). Loopback only.

Several sites at once, one per *key*: `Serve.start root key` returns the running server
of `key` when it serves `root`, else replaces it; `Serve.stop key`, `Serve.stopAll`. The keys in use
are `docsKey` (the IDEiL manual, Help: Documentation) and, for a blueprint, the realpath of its
project root (`Ideil.Project.Session.canonical`, in `Ideil.UI.App`), so a blueprint and the manual are served side by side.

* One accept loop (a dedicated task polling the listening socket every 200 ms, so `stop` ends it)
  and one dedicated task per connection: read the request head (≤ 64 KiB, 10 s socket timeouts in
  `c/ideil_net.c`), answer, close (`Connection: close`).
* `GET` and `HEAD`; the path is percent-decoded (UTF-8: `%E2%80%99`, `'`, spaces), query and
  fragment dropped; `.` segments skipped, any `..` segment refused (403), as is a NUL; a directory
  serves its `index.html`, and is first redirected (301) to its `/`-terminated URL so the page's
  relative links resolve; anything else missing is 404.
* `Range: bytes=a-b | a- | -n` gives 206 with `Content-Range` (unsatisfiable: 416); content types
  by extension (`contentType`).

The request parsing and the path resolution are pure (`parseRequest`, `resolvePath`, `parseRange`)
and unit-tested; `LeanTests` also run a real server against a temporary directory.
-/

namespace Ideil.Project.Serve

open Ideil.Rt Ideil.Rt.IO

/-- Percent-decoding of a URL path (bytes, then UTF-8); `none` when malformed or not UTF-8. -/
def percentDecode (s : String) : Option String := Id.run do
  let hex (c : Char) : Option Nat :=
    if '0' ≤ c && c ≤ '9' then some (c.toNat - '0'.toNat)
    else if 'a' ≤ c && c ≤ 'f' then some (c.toNat - 'a'.toNat + 10)
    else if 'A' ≤ c && c ≤ 'F' then some (c.toNat - 'A'.toNat + 10) else none
  let cs := s.toList.toArray
  let mut out : ByteArray := .empty
  let mut i := 0
  while i < cs.size do
    let c := cs[i]!
    if c == '%' then
      match (cs[i+1]?.bind hex), (cs[i+2]?.bind hex) with
      | some a, some b => out := out.push (a * 16 + b).toUInt8; i := i + 3
      | _, _ => return none
    else
      out := out ++ (String.singleton c).toUTF8
      i := i + 1
  return String.fromUTF8? out

/-- A parsed request: method, the raw target, the `Range` header. -/
structure Request where
  /-- The method (`GET`, `HEAD`, …). -/
  method : String
  /-- The request target as sent (path, query, fragment; still percent-encoded). -/
  target : String
  /-- The `Range` header's value, if any. -/
  range? : Option String := none
deriving Repr, BEq, Inhabited

/-- The request line and the `Range` header of a request head (`none`: not HTTP). -/
def parseRequest (head : String) : Option Request :=
  let lines := (head.splitOn "\r\n").map (·.trimAscii.toString)
  match lines with
  | first :: rest =>
    match first.splitOn " " with
    | [m, t, v] =>
      if !v.startsWith "HTTP/" then none else
      let range? := rest.findSome? fun l =>
        match l.splitOn ":" with
        | k :: vs => if k.trimAscii.toString.toLower == "range" then some (":".intercalate vs).trimAscii.toString else none
        | [] => none
      some { method := m, target := t, range? }
    | _ => none
  | [] => none

/-- What a request path resolves to. -/
inductive Resolved where
  /-- The file at these path segments (below the root). -/
  | file (segs : List String)
  /-- A directory: its `index.html`, after a redirect when the URL lacks the final `/`. -/
  | dir (segs : List String) (needsSlash : Bool)
  /-- A `..` segment, a NUL or a backslash: refused (403). -/
  | forbidden
  /-- Not a path (no leading `/`) or bad percent-encoding (400). -/
  | bad
deriving Repr, BEq, Inhabited

/-- The segments of a request target: query and fragment dropped, percent-decoded, `.` and empty
segments skipped; `..` or a NUL is `forbidden`. (`dir` vs `file` is decided against the disk.) -/
def resolvePath (target : String) : Resolved :=
  let path := ((target.splitOn "?").headD "").splitOn "#" |>.headD ""
  if !path.startsWith "/" then .bad else
  match percentDecode path with
  | none => .bad
  | some p =>
    let segs := (p.splitOn "/").filter fun x => !x.isEmpty && x != "."
    if segs.any (· == "..") || p.contains '\x00' || segs.any (·.contains '\\') then .forbidden
    else if p.endsWith "/" then .dir segs false
    else .file segs

/-- `Range: bytes=…` against a file of `size` bytes: `some (some (a, b))` the inclusive byte
span, `some none` unsatisfiable, `none` no (usable) range: the whole file. -/
def parseRange (h : String) (size : Nat) : Option (Option (Nat × Nat)) :=
  if !h.startsWith "bytes=" then none else
  let spec := (h.drop 6).toString
  if spec.contains ',' then none else  -- several ranges: the whole file
  match spec.splitOn "-" with
  | [a, b] =>
    match a.trimAscii.toString.toNat?, b.trimAscii.toString.toNat? with
    | some x, some y => some (if x ≤ y && x < size then some (x, min y (size - 1)) else none)
    | some x, none => if b.trimAscii.isEmpty then some (if x < size then some (x, size - 1) else none) else none
    | none, some n => if a.trimAscii.isEmpty then some (if n > 0 && size > 0 then some (size - min n size, size - 1) else none) else none
    | none, none => none
  | _ => none

/-- The `Content-Type` of a file name. -/
def contentType (name : String) : String :=
  let ext := ((name.splitOn ".").getLast!).toLower
  match ext with
  | "html" | "htm" => "text/html; charset=utf-8"
  | "css" => "text/css; charset=utf-8"
  | "js" | "mjs" => "text/javascript; charset=utf-8"
  | "json" | "map" => "application/json"
  | "svg" => "image/svg+xml"
  | "png" => "image/png"
  | "jpg" | "jpeg" => "image/jpeg"
  | "gif" => "image/gif"
  | "webp" => "image/webp"
  | "ico" => "image/x-icon"
  | "woff" => "font/woff"
  | "woff2" => "font/woff2"
  | "ttf" => "font/ttf"
  | "otf" => "font/otf"
  | "wasm" => "application/wasm"
  | "pdf" => "application/pdf"
  | "xml" => "application/xml"
  | "txt" | "md" | "lean" => "text/plain; charset=utf-8"
  | _ => "application/octet-stream"

/-- A response head. -/
def head (code : Nat) (reason : String) (headers : List (String × String)) : String :=
  s!"HTTP/1.1 {code} {reason}\r\n" ++ String.join (headers.map fun (k, v) => s!"{k}: {v}\r\n") ++
    "Connection: close\r\nServer: ideil\r\n\r\n"

private def textResponse (code : Nat) (reason : String) (method : String) : ByteArray :=
  let body := s!"{code} {reason}\n"
  (head code reason [("Content-Type", "text/plain; charset=utf-8"), ("Content-Length", toString body.utf8ByteSize)]).toUTF8 ++
    (if method == "HEAD" then .empty else body.toUTF8)

/-- Percent-encoding of a path segment for a `Location` header. -/
def encodeSegment (s : String) : String :=
  let ok (b : UInt8) : Bool := (b ≥ 0x30 && b ≤ 0x39) || (b ≥ 0x41 && b ≤ 0x5A) || (b ≥ 0x61 && b ≤ 0x7A) ||
    b == 0x2D || b == 0x2E || b == 0x5F || b == 0x7E
  let hexd := "0123456789ABCDEF".toList.toArray
  s.toUTF8.foldl (init := "") fun acc b =>
    if ok b then acc.push (Char.ofNat b.toNat) else acc ++ s!"%{hexd[(b >>> 4).toNat]!}{hexd[(b &&& 15).toNat]!}"

/-- The response to `req` for the site at `root`. -/
def respond (root : System.FilePath) (req : Request) : IO ByteArray := do
  if req.method != "GET" && req.method != "HEAD" then return textResponse 405 "Method Not Allowed" req.method
  let file (segs : List String) : System.FilePath := segs.foldl (fun (p : System.FilePath) (x : String) => p / x) root
  let (segs, redirect) ← match resolvePath req.target with
    | .forbidden => return textResponse 403 "Forbidden" req.method
    | .bad => return textResponse 400 "Bad Request" req.method
    | .dir segs _ => pure (segs ++ ["index.html"], false)
    | .file segs =>
      if ← isDir (file segs) then pure (segs ++ ["index.html"], true) else pure (segs, false)
  let p := file segs
  let st ← try some <$> stat p catch _ => pure none
  match st with
  | some st =>
    if st.kind != .file then return textResponse 404 "Not Found" req.method
    if redirect then
      let loc := "/" ++ "/".intercalate ((segs.dropLast).map encodeSegment) ++ "/"
      return (head 301 "Moved Permanently" [("Location", loc), ("Content-Length", "0")]).toUTF8
    let data ← readBytes p
    let ct := contentType (segs.getLast?.getD "")
    let body := if req.method == "HEAD" then ByteArray.empty else data
    match req.range?.bind (parseRange · data.size) with
    | some none =>
      return (head 416 "Range Not Satisfiable" [("Content-Range", s!"bytes */{data.size}"), ("Content-Length", "0")]).toUTF8
    | some (some (a, b)) =>
      let part := if req.method == "HEAD" then ByteArray.empty else data.extract a (b + 1)
      return (head 206 "Partial Content" [("Content-Type", ct), ("Content-Length", toString (b + 1 - a)),
        ("Content-Range", s!"bytes {a}-{b}/{data.size}"), ("Accept-Ranges", "bytes"), ("Cache-Control", "no-cache")]).toUTF8 ++ part
    | none =>
      return (head 200 "OK" [("Content-Type", ct), ("Content-Length", toString data.size), ("Accept-Ranges", "bytes"),
        ("Cache-Control", "no-cache")]).toUTF8 ++ body
  | none => return textResponse 404 "Not Found" req.method

/-- Serve one connection: read the head, answer, close. -/
partial def serveConn (root : System.FilePath) (c : Fd) : IO Unit := do
  try
    let rec readHead (acc : ByteArray) : IO ByteArray := do
      if acc.size > 65536 then return acc
      let s := String.fromUTF8? acc |>.getD ""
      if (s.splitOn "\r\n\r\n").length > 1 then return acc
      let b ← c.readSome 8192
      if b.isEmpty then return acc else readHead (acc ++ b)
    let raw ← readHead .empty
    let txt := (String.fromUTF8? raw).getD ""
    let headTxt := (txt.splitOn "\r\n\r\n").headD ""
    let out ← match parseRequest headTxt with
      | some req => respond root req
      | none => pure (textResponse 400 "Bad Request" "GET")
    c.writeAll out
  catch _ => pure ()
  c.close

/-- A running server. -/
structure Server where
  /-- The directory served. -/
  root : System.FilePath
  /-- The loopback port it listens on. -/
  port : Nat
  /-- The listening socket (closed by the accept loop once `stopRef` is set). -/
  listenFd : Fd
  /-- Set by `Server.stop`; the accept loop checks it every 200 ms. -/
  stopRef : IO.Ref Bool
  /-- The accept loop's task. -/
  loop : Task (Except IO.Error Unit)

/-- `http://127.0.0.1:<port>/`. -/
def Server.url (s : Server) : String := s!"http://127.0.0.1:{s.port}/"

/-- Serve `root` on `127.0.0.1:port` (`none`: a free port). Not registered under a key: the caller
stops it (`Server.stop`). -/
def listen (root : System.FilePath) (port? : Option Nat := none) : IO Server := do
  let (fd, port) ← Net.listen (port?.getD 0)
  let stopRef ← IO.mkRef false
  let loop ← IO.asTask (prio := .dedicated) do
    while !(← stopRef.get) do
      let ready ← Rt.poll #[(fd, .input)] 200
      if ready.any id then
        repeat
          match ← Net.accept fd with
          | some c => discard <| IO.asTask (prio := .dedicated) (serveConn root c)
          | none => break
    fd.close
  return { root, port, listenFd := fd, stopRef, loop }

/-- Stop accepting (the loop closes the socket within 200 ms; connections in flight finish). -/
def Server.stop (s : Server) : IO Unit := s.stopRef.set true

/-- The process's site servers by key (`start`). -/
initialize servers : IO.Ref (Std.HashMap String Server) ← IO.mkRef {}

/-- The key of the IDEiL manual's server (Help: Documentation). -/
def docsKey : String := "docs"

/-- Round 5 B7: the port tried first for `root`, the same in every run (41000–48999, below macOS's
ephemeral range): a page's origin, and so its `localStorage` (the blueprint's light / dark choice,
its sidebar state), stays the same across restarts. -/
def preferredPort (root : System.FilePath) : Nat := 41000 + (hash root.toString).toNat % 8000

/-- The server of `key` serving `root`: the running one when it serves `root`, else a new one (the
old one of that key stops) on `preferredPort root`, or on a free port when that one is taken (by
another process, or by another key's server of the same root). Other keys' servers keep running. -/
def start (root : System.FilePath) (key : String) : IO Server := do
  if let some s := (← servers.get)[key]? then
    if s.root == root && !(← s.stopRef.get) then return s
    s.stop
  let s ← try listen root (some (preferredPort root)) catch _ => listen root
  servers.modify (·.insert key s)
  return s

/-- The running server of `key`, if any. -/
def get? (key : String) : IO (Option Server) := do
  match (← servers.get)[key]? with
  | some s => return if ← s.stopRef.get then none else some s
  | none => return none

/-- Stop the server of `key`, if any (the others keep running). -/
def stop (key : String) : IO Unit := do
  if let some s := (← servers.get)[key]? then s.stop
  servers.modify (·.erase key)

/-- Stop every site server of the process (the editor quits). -/
def stopAll : IO Unit := do
  for (_, s) in (← servers.get).toList do s.stop
  servers.set {}

end Ideil.Project.Serve
