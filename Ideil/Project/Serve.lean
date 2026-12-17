/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.Net
import Std.Data.HashMap
import Std.Data.HashSet
import Std.Sync.Mutex
import Ideil.Core.Hex
import Ideil.Core.Url
import Ideil.Core.Path
import Ideil.Rt.SharedRuntime
import Ideil.Term.Base64

/-!
# In-process static site server

`Serve.listen root port?` serves the files under `root` on `http://127.0.0.1:<port>/<token>/`
until `Server.stop`. `root` is a built blueprint site, `_out/site/html-multi`, or the bundled
manual. There is no child process. A `vbp build --serve` preview is different, because it runs a
server process tree. The server uses loopback only. The Blueprint viewer and Help: Documentation
use it.

More than one site can run at the same time, one for each *key*. `Serve.start root key` returns
the running server of `key` when it serves `root`, else it replaces it. `Serve.stop key` and
`Serve.stopAll` stop servers. The keys in use are these:

* `docsKey`: the IDEiL manual, Help: Documentation;
* for a blueprint, the real path of its project root (`Ideil.Project.Session.canonical`, in
  `Ideil.UI.App`).

Thus a blueprint and the manual are served next to each other.

More than one site can be under one token (`Site.mounts`):

* `/<token>/<name>/…` is a path in the site mounted as `name`;
* `/<token>/` is a page given to `listen` (`Site.index`);
* any other first segment gives 404.

Help: Documentation serves the manual and the bundled books in this way
(`Ideil.Project.Docs.sites`). Thus the books have one origin with the manual, and links between
them stay in the tab. Each check below applies to each mounted site against its own root.

## Main definitions

* `listen`, `Server.stop`, `Server.url`: one server on a port, not registered.
* `start`, `get?`, `stop`, `stopAll`: the keyed servers of the process.
* `parseRequest`, `admitted`, `stripToken`, `resolvePath`, `parseRange`: the pure request handling.
* `contentPolicy`, `inlineScriptHashes`, `policyFor`: the content policy of each response.
* `FS`, `FS.disk`, `locate`, `respond`: the answer, over a file system given as a record (the disk
  in the app, a model in proofs and tests).

## Implementation notes

* Who can ask. The server answers only requests that obey all of these rules. Else the answer is
  403.
  * The `Host` is `127.0.0.1:<port>` or `localhost:<port>`. The server refuses a page that gets to
    the port under a different name, by DNS rebinding.
  * There is no foreign `Origin` and no `Sec-Fetch-Site: cross-site`.
  * The path starts with the token of the server: 32 hex digits, random for each server
    (`newToken`). Thus a person cannot guess the URL of a site from its port.
* What it serves. The path below the token is percent-decoded (UTF-8: `%E2%80%99`, `'`, spaces).
  Query and fragment are dropped (a redirect keeps the query, `redirectQuery`), and `.` segments are
  skipped. The server refuses (403) any `..` segment, and a NUL or a backslash anywhere in the path.
  The *real* path of the file (links resolved) must be inside the real path of the root (`inside`),
  else the answer is 403. Thus a symbolic link in the site cannot get to a file or a directory
  outside it. The file that the server reads is the real path that it checked. A directory serves
  its `index.html`. The server first redirects it (301) to its URL that ends in `/`, so that the
  relative links of the page resolve. Anything else that is missing gives 404.
* How much at the same time:
  * One accept loop runs in a dedicated task that polls the listening socket every 200 ms, so
    `stop` ends it.
  * One dedicated task runs for each connection, at most `maxConns` (32) at a time. The next
    connection gets 503 and is closed immediately.
  * A connection must send its request head (≤ 64 KiB) in `deadlineMs` (10 s) in total, at any
    speed. Then the server answers it and closes it (`Connection: close`).
  * The server finds the end of a head in its bytes. Thus it answers a head that is not UTF-8
    immediately (400), and a head longer than 64 KiB gets 431.
  * Some errors of the accept loop make it wait and try again. These are all errors other than a
    connection that is gone before the loop took it (a process out of descriptors). The loop ends
    only by `stop`. If the loop of a server ends anyway, `start` replaces the server, and `get?`
    does not return it.
* `GET` and `HEAD`. `Range: bytes=a-b | a- | -n` gives 206 with `Content-Range` (416 when it cannot
  be satisfied). Content types come from the extension (`contentType`).
* The release-written folder. Help: Documentation names the manual's `Proved-Properties/`, whose
  pages the release writes from the verdict of its sealed build (`Site.strict`). Below it, the
  server serves only `index.html`, `<folder>/index.html` and the style sheet `chapterSheet`, with
  the strict policy `chapterPolicy` (no script at all), and refuses (403) every other file there.
  The test is on the real path, so a request in another letter case or through a link gets the same
  answer.
* What a page can do. Each response carries these headers:
  * the content policy `contentPolicy` (defense in depth, in `head`, so no answer goes without
    it);
  * `X-Content-Type-Options: nosniff` (a browser takes the content type as sent, and never
    guesses a different one from the bytes).

  The policy of a page names the hashes of the inline script elements in its head
  (`inlineScriptHashes`). These are the only inline scripts that run. All the inline scripts of
  the sites are in the head, and the text of a page is in its body.

`LeanTests/ServeHardening.lean` tests the checks over a model and against a real server (links out
of the root, `Host`, `Origin`, the token, the connection cap). `LeanTests/WebTabs.lean` tests the
rest.

## References

* `docs/SECURITY.md` S-2 and S-3, and `docs/design/site-server.md`.
* `docs/design/site-server.md`: the content policy, measured directive by directive.
-/

namespace Ideil.Project.Serve

open Ideil.Rt Ideil.Rt.IO

/-- A parsed request: method, the raw target, the headers the server reads. -/
structure Request where
  /-- The method (`GET`, `HEAD`, …). -/
  method : String
  /-- The request target as sent (path, query, fragment, still percent-encoded). -/
  target : String
  /-- The `Range` header's value, if any. -/
  range? : Option String := none
  /-- The `Host` header's value, if any. -/
  host? : Option String := none
  /-- The `Origin` header's value, if any. -/
  origin? : Option String := none
  /-- The `Sec-Fetch-Site` header's value, if any. -/
  fetchSite? : Option String := none
deriving Repr, BEq, Inhabited

/-- The value of the first header line `name: value` among `lines`, trimmed. `name` is in lower
case, and the comparison with the name of the header ignores case. -/
def headerValue? (lines : List String) (name : String) : Option String :=
  lines.findSome? fun l =>
    match l.splitOn ":" with
    | k :: vs =>
      if k.trimAscii.toString.toLower == name then some (":".intercalate vs).trimAscii.toString
      else none
    | [] => none

/-- The request line and the headers the server reads (`Range`, `Host`, `Origin`,
`Sec-Fetch-Site`) of a request head (`none`: not HTTP). -/
def parseRequest (head : String) : Option Request :=
  let lines := (head.splitOn "\r\n").map (·.trimAscii.toString)
  match lines with
  | first :: rest =>
    match first.splitOn " " with
    | [m, t, v] =>
      if !v.startsWith "HTTP/" then none else
      some { method := m, target := t, range? := headerValue? rest "range",
             host? := headerValue? rest "host", origin? := headerValue? rest "origin",
             fetchSite? := headerValue? rest "sec-fetch-site" }
    | _ => none
  | [] => none

/-- What a server serves: the root's real path (links resolved), the port it listens on (for the
`Host` and `Origin` checks) and its path token. -/
structure Site where
  /-- The real path of the directory served. -/
  root : System.FilePath
  /-- The loopback port. -/
  port : Nat
  /-- The token that each path starts with (`/<token>/…`). It is never empty for a server that runs.
  -/
  token : String
  /-- More than one site under one token (`[]`: only `root`). The first path segment names one site,
  and the rest is a path in the real root of that site. `/<token>/` itself is `index`. -/
  mounts : List (String × System.FilePath) := []
  /-- The page at `/<token>/` (and `/<token>/index.html`) when there are `mounts`. -/
  index : String := ""
  /-- The real paths of the folders whose pages the release writes itself (the manual's
  `Proved-Properties/`, `Docs.provedDir`): below one, only `index.html`, `<folder>/index.html` and
  `chapterSheet` are served, each with `chapterPolicy` (`chapterAnswer`). -/
  strict : List System.FilePath := []
deriving Repr, BEq, Inhabited

/-- True if `h` is a `Host` header that names this server: `127.0.0.1:<port>` or `localhost:<port>`
(the name in any case). Any other name is a page that got to the port under a name of its own (DNS
rebinding). -/
def hostOk (port : Nat) (h : String) : Bool :=
  let h := h.toLower
  h == s!"127.0.0.1:{port}" || h == s!"localhost:{port}"

/-- True if `o` is an `Origin` header of the pages of this server (`http://127.0.0.1:<port>`,
`http://localhost:<port>`). `null` and each other origin are foreign. -/
def originOk (port : Nat) (o : String) : Bool :=
  let o := o.toLower
  o == s!"http://127.0.0.1:{port}" || o == s!"http://localhost:{port}"

/-- True if the server can answer `req` at all. The request must have a `Host` of this server, no
foreign `Origin`, and no `Sec-Fetch-Site: cross-site`. -/
def admitted (site : Site) (req : Request) : Bool :=
  req.host?.any (hostOk site.port) && req.origin?.all (originOk site.port) &&
    req.fetchSite?.all (·.toLower != "cross-site")

/-- The request target below the token prefix:

* `some "/…"` for a target `/<token>/…`;
* `some ""` for exactly `/<token>` (redirected to `/<token>/`);
* `none` without the token, and always `none` for an empty token. -/
def stripToken (token target : String) : Option String :=
  let pre := "/" ++ token
  if token.isEmpty then none
  else if target == pre then some ""
  else if target.startsWith (pre ++ "/") then some (target.drop pre.length).toString
  else none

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

/-- The segments of a request target. Query and fragment are dropped, the segments are
percent-decoded, and `.` and empty segments are skipped. A `..` segment, a NUL or a backslash is
`forbidden`. The disk decides between `dir` and `file`. -/
def resolvePath (target : String) : Resolved :=
  let path := ((target.splitOn "?").headD "").splitOn "#" |>.headD ""
  if !path.startsWith "/" then .bad else
  match Ideil.Core.Url.percentDecode path with
  | none => .bad
  | some p =>
    let segs := (p.splitOn "/").filter fun x => !x.isEmpty && x != "."
    if segs.any (· == "..") || p.contains '\x00' || segs.any (·.contains '\\') then .forbidden
    else if p.endsWith "/" then .dir segs false
    else .file segs

/-- `Range: bytes=…` against a file of `size` bytes (RFC 9110, section 14):

* `some (some (a, b))`: one satisfiable range, the inclusive byte span `a`–`b` inside the file;
* `some none`: one valid range that the file cannot satisfy (its first byte is at or after the end,
  or a suffix of length 0, or any range of an empty file): the answer is 416;
* `none`: no range that the server uses, thus the full file (200). These are a unit other than
  `bytes`, a header that is not valid (`5-3`, text, a third number), and more than one range. The
  RFC lets a server ignore such a header. -/
def parseRange (h : String) (size : Nat) : Option (Option (Nat × Nat)) :=
  if !h.startsWith "bytes=" then none else
  let spec := (h.drop 6).toString
  if spec.contains ',' then none else  -- several ranges: the whole file
  match spec.splitOn "-" with
  | [a, b] =>
    match a.trimAscii.toString.toNat?, b.trimAscii.toString.toNat? with
    | some x, some y =>
      -- a last byte before the first one is not a valid range: ignored
      if x ≤ y then some (if x < size then some (x, min y (size - 1)) else none) else none
    | some x, none =>
      if b.trimAscii.isEmpty then some (if x < size then some (x, size - 1) else none) else none
    | none, some n =>
      if a.trimAscii.isEmpty then
        some (if n > 0 && size > 0 then some (size - min n size, size - 1) else none)
      else none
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

/-! ### The content policy -/

/-- The Content-Security-Policy that each response of the server carries. It is defense in depth for
each site that IDEiL serves: the manual, the books, blueprint sites, and sites generated from
code. `scriptHashes` are the `'sha256-…'` sources of the inline script elements in the head of
the page of the answer (`inlineScriptHashes`), and none for anything else. This is what each
directive permits:

* `default-src 'self'`: a page loads nothing from outside its own site (the origin of the server,
  `127.0.0.1` and the port of the site). This includes images, fonts, styles, fetches and
  workers.
* `script-src 'self' <hashes>`: script runs only from the files of the site and from the inline
  script elements in the head of the page as served (`inlineScriptHashes`). An inline script in
  the body of the page, a script inserted later and a script address (`javascript:` URL) do not
  run. No WebAssembly is compiled. The dependency graph of a blueprint site is drawn when the site
  is generated, so no served page uses WebAssembly.
* `script-src-attr 'none'`: no inline event-handler attribute runs, on any element.
* `style-src 'self' 'unsafe-inline'`: the style sheets and inline styles of the site. The pages and
  their typeset formulas set styles inline. A style loads nothing from a different place, because
  `default-src` applies.
* `object-src 'none'`: no plug-in content.
* `base-uri 'self'`: the base address of a page stays in its site (the pages set it to the root of
  the site).
* `form-action 'none'`: no form is sent anywhere.
* `frame-src 'none'`, `frame-ancestors 'none'`: no frame in a page, and no page in a frame.

Each directive was chosen from measurements of each kind of site in the web view of IDEiL (see the
references of the module docstring). -/
def contentPolicy (scriptHashes : List String := []) : String :=
  let scripts := " ".intercalate ("'self'" :: scriptHashes)
  s!"default-src 'self'; script-src {scripts}; script-src-attr 'none'; \
    style-src 'self' 'unsafe-inline'; object-src 'none'; base-uri 'self'; form-action 'none'; \
    frame-src 'none'; frame-ancestors 'none'"

/-- The Content-Security-Policy of a page of a release-written folder (`Site.strict`): no script, no
fetch, no font or image, no frame, no form, no base address and no inline style; only the style
sheets of the server, of which the folder has one (`chapterSheet`). The pages the release writes
need nothing else, so even an altered page there runs no script. -/
def chapterPolicy : String :=
  "default-src 'none'; style-src 'self'; base-uri 'none'; form-action 'none'; \
    frame-ancestors 'none'"

/-- The name of the one style sheet of a release-written folder, which the release writes beside its
pages (`scripts/proved-pages.py`). -/
def chapterSheet : String := "chapter.css"

/-- How a request below a release-written folder is answered: `none` when the real path `rp` is
below no folder of `strict`; `some true` when it is the folder's `index.html`, its `chapterSheet` or
the `index.html` of one folder in it (served with `chapterPolicy`); `some false` for anything else
there (refused, 403), so no other file of the folder, whatever put it there, is served. -/
def chapterAnswer (strict : List System.FilePath) (rp : System.FilePath) : Option Bool :=
  strict.findSome? fun d =>
    if Ideil.Core.Path.within d.toString rp.toString && rp.toString != d.toString then
      let rel := (rp.toString.drop (d.toString.length + 1)).toString
      some (match rel.splitOn "/" with
        | [name] => name == "index.html" || name == chapterSheet
        | [x, "index.html"] => !x.isEmpty
        | _ => false)
    else none

/-- The byte `b` in ASCII lower case. -/
def lowerByte (b : UInt8) : UInt8 := if 65 ≤ b && b ≤ 90 then b + 32 else b

/-- True if the ASCII lower-case bytes `p` occur in `bs` at `i`, with ASCII case ignored. -/
def bytesAt (bs : ByteArray) (i : Nat) (p : ByteArray) : Bool := Id.run do
  if bs.size < i + p.size then return false
  for k in [0:p.size] do
    if lowerByte (bs[i + k]?.getD 0) != p[k]?.getD 0 then return false
  return true

/-- The first `i ≥ start` at which the ASCII lower-case text `pat` occurs in `bs`, ASCII case
ignored (`bytesAt`), if any. -/
def findBytes (bs : ByteArray) (pat : String) (start : Nat) : Option Nat := Id.run do
  let p := pat.toUTF8
  let first := p[0]?.getD 0
  for i in [start:bs.size] do
    if lowerByte (bs[i]?.getD 0) == first && bytesAt bs i p then return some i
  return none

/-- The attributes of a start tag's text after its name, as (name in ASCII lower case, value):
`a="x"`, `a='x'`, `a=x` and `a` (empty value). -/
def tagAttrs (s : String) : List (String × String) :=
  go s.toList s.length []
where
  /-- One attribute for each step. `fuel` is the bound on the steps (each step consumes at least one
character). -/
  go : List Char → Nat → List (String × String) → List (String × String)
    | [], _, acc | _, 0, acc => acc.reverse
    | c :: cs, fuel + 1, acc =>
      if c.isWhitespace || c == '/' then go cs fuel acc else
      let all := c :: cs
      let name := all.takeWhile fun x => !x.isWhitespace && x != '=' && x != '/' && x != '>'
      let rest := (all.drop (max name.length 1)).dropWhile Char.isWhitespace
      let key := (String.ofList name).toLower
      match rest with
      | '=' :: r =>
        let r := r.dropWhile Char.isWhitespace
        let (v, after) := match r with
          | q :: r2 =>
            if q == '"' || q == '\'' then
              let v := r2.takeWhile (· != q)
              (v, r2.drop (v.length + 1))
            else
              let v := r.takeWhile fun x => !x.isWhitespace && x != '>'
              (v, r.drop v.length)
          | [] => ([], [])
        go after fuel ((key, String.ofList v) :: acc)
      | _ => go rest fuel ((key, "") :: acc)

/-- True if a script element with the attributes `attrs` holds script that a page runs inline. It
has no `src`, and its `type` is absent, empty, `module`, `importmap` or a JavaScript type. A data
block of a different type runs nothing, and has no hash. -/
def runsInline (attrs : List (String × String)) : Bool :=
  !(attrs.any (·.1 == "src")) &&
    match attrs.lookup "type" with
    | none => true
    | some ty =>
      let ty := ty.trimAscii.toString.toLower
      ty.isEmpty || ty == "module" || ty == "importmap" ||
        ["javascript", "ecmascript", "jscript", "livescript"].any fun k => (ty.splitOn k).length > 1

/-- `bs` with its line ends as an HTML parser leaves them in a script's text: CR LF and a lone CR
become LF. -/
def normalizeNewlines (bs : ByteArray) : ByteArray := Id.run do
  let mut out := ByteArray.emptyWithCapacity bs.size
  for i in [0:bs.size] do
    let b := bs[i]?.getD 0
    if b == 13 then
      if bs[i + 1]?.getD 0 != 10 then out := out.push 10
    else out := out.push b
  return out

/-- The bytes of the lower-case hex text `h` (the answer of `sha256Bytes`). Pairs that are not hex
digits are not included. -/
def hexBytes (h : String) : ByteArray := Id.run do
  let cs := h.toList.toArray
  let mut out := ByteArray.empty
  for i in [0:cs.size / 2] do
    let digit (k : Nat) : Option Nat := Ideil.Core.Hex.hexVal? (cs[k]?.getD ' ')
    match digit (2 * i), digit (2 * i + 1) with
    | some a, some b => out := out.push (a * 16 + b).toUInt8
    | _, _ => pure ()
  return out

/-- The `'sha256-<base64>'` source of a script's text `text`. -/
def scriptHash (text : ByteArray) : String :=
  s!"'sha256-{Ideil.Term.Base64.encode (hexBytes (Ideil.Rt.sha256Bytes (normalizeNewlines text)))}'"

/-- True if the byte `b` can follow the name of a tag: `>`, `/` or ASCII white space. -/
def endsTagName (b : UInt8) : Bool := b == 62 || b == 47 || b == 32 || (9 ≤ b && b ≤ 13)

/-- The first `i` in `[start, stop)` where the page `html`'s head ends: a `</head` or `<body` tag
(ASCII case ignored), if any. -/
def headEndIn (html : ByteArray) (start stop : Nat) : Option Nat := Id.run do
  let close := "</head".toUTF8
  let body := "<body".toUTF8
  for i in [start:min stop html.size] do
    if html[i]?.getD 0 != 60 then continue
    if bytesAt html i close && endsTagName (html[i + close.size]?.getD 62) then return some i
    if bytesAt html i body && endsTagName (html[i + body.size]?.getD 62) then return some i
  return none

/-- The content sources of the inline script elements in the head of the page `html` that run
(`runsInline`). Each occurs one time, in the order of their first occurrence. A source is the text
from the end of a `<script …>` start tag (with quotes in its attributes) to the next `</script`.

The head ends at the first `</head` or `<body` tag outside the text of a script (`headEndIn`). A
script element after that tag gets no hash, and a page without that tag gets none. On each
measured site, the inline scripts of the site are in the head. The measured sites are the manual,
the books, Verso blueprint sites, and sites generated from code with their stats pages. The text
of a page is in its body. Thus a script element that got to the body from the text does not run. -/
def inlineScriptHashes (html : ByteArray) : List String := Id.run do
  let mut out : Array String := #[]
  let mut seen : Std.HashSet String := {}
  let mut pos := 0
  let mut headEnded := false
  for _ in [0:html.size] do
    let next? := findBytes html "<script" pos
    -- the head ends before the next script element: no later one is in the head
    if (headEndIn html pos (next?.getD html.size)).isSome then
      headEnded := true
      break
    let some i := next? | break
    let after := i + 7
    -- `<scripts>` and the like are other elements
    unless endsTagName (html[after]?.getD 0) do
      pos := after
      continue
    -- the start tag's end, quotes honoured
    let mut quote : UInt8 := 0
    let mut close? : Option Nat := none
    for j in [after:html.size] do
      let b := html[j]?.getD 0
      if quote != 0 then
        if b == quote then quote := 0
      else if b == 34 || b == 39 then quote := b
      else if b == 62 then
        close? := some j
        break
    let some close := close? | break
    let attrs := tagAttrs (String.fromUTF8? (html.extract after close) |>.getD "")
    let start := close + 1
    let stop := (findBytes html "</script" start).getD html.size
    if runsInline attrs then
      let h := scriptHash (html.extract start stop)
      unless seen.contains h do
        seen := seen.insert h
        out := out.push h
    pos := stop
  return if headEnded then out.toList else []

/-- The content policy of a response with the bytes `data` of the file `name`. For a page, it names
the hashes of the inline scripts in its head (`inlineScriptHashes`). For any other file, it names
none. -/
def policyFor (name : String) (data : ByteArray) : String :=
  if (contentType name).startsWith "text/html" then contentPolicy (inlineScriptHashes data)
  else contentPolicy

/-- A response head, with the content policy `policy` (`contentPolicy`) and `nosniff`. -/
def head (code : Nat) (reason : String) (headers : List (String × String))
    (policy : String := contentPolicy) : String :=
  s!"HTTP/1.1 {code} {reason}\r\n" ++ String.join (headers.map fun (k, v) => s!"{k}: {v}\r\n") ++
    s!"Content-Security-Policy: {policy}\r\n" ++ "X-Content-Type-Options: nosniff\r\n" ++
    "Connection: close\r\nServer: ideil\r\n\r\n"

/-- The body of an answer: bytes in memory, or the span of `len` bytes from `off` of the file at the
real path `path`. The server sends a file span from the file in bounded pieces
(`sendFileSpan`). -/
inductive Body where
  /-- These bytes. -/
  | bytes (b : ByteArray)
  /-- `len` bytes of the file `path`, from the byte `off`. -/
  | file (path : System.FilePath) (off len : Nat)
deriving BEq, Inhabited

/-- An answer: the response head (status line and headers) and the body. -/
structure Reply where
  /-- The status line and the headers, up to the blank line. -/
  head : ByteArray
  /-- The body. -/
  body : Body := .bytes .empty
deriving Inhabited

/-- The file that the body of `r` comes from, if any. -/
def Reply.file? (r : Reply) : Option System.FilePath :=
  match r.body with
  | .file p _ _ => some p
  | .bytes _ => none

/-- An answer whose bytes are all in `b` (the head and the body). -/
def Reply.ofBytes (b : ByteArray) : Reply := { head := b }

/-- A short plain-text answer `<code> <reason>` (no body for `HEAD`). -/
def textResponse (code : Nat) (reason : String) (method : String) : ByteArray :=
  let body := s!"{code} {reason}\n"
  (head code reason [("Content-Type", "text/plain; charset=utf-8"),
      ("Content-Length", toString body.utf8ByteSize)]).toUTF8 ++
    (if method == "HEAD" then .empty else body.toUTF8)

/-- Percent-encoding of a path segment for a `Location` header. -/
def encodeSegment (s : String) : String :=
  let ok (b : UInt8) : Bool :=
    (b ≥ 0x30 && b ≤ 0x39) || (b ≥ 0x41 && b ≤ 0x5A) || (b ≥ 0x61 && b ≤ 0x7A) ||
      b == 0x2D || b == 0x2E || b == 0x5F || b == 0x7E
  s.toUTF8.foldl (init := "") fun acc b =>
    if ok b then acc.push (Char.ofNat b.toNat)
    else acc ++ "%" ++ Ideil.Core.Hex.hexByteUpper b.toNat

/-- The file system that `respond` sees, as a record, so that a model can replace the disk (tests,
proofs). `realPath` resolves each link (`none`: no such path). `stat` tells what a real path is
(`none`: nothing there). `size` gives the size of a file from its metadata, and `readRange` reads a
span of it. The instance of the app is `FS.disk`. -/
structure FS (m : Type → Type) where
  /-- The real path of `p` (`realpath(3)`), `none` when it does not exist. -/
  realPath : System.FilePath → m (Option System.FilePath)
  /-- What `p` is, `none` when it cannot be stat'ed. -/
  stat : System.FilePath → m (Option Kind)
  /-- The size in bytes of the file `p`, from its metadata (0 when it cannot be stat'ed). -/
  size : System.FilePath → m Nat
  /-- At most `len` bytes of the file `p` from the byte `off` (fewer at its end). -/
  readRange : System.FilePath → (off len : Nat) → m ByteArray
  /-- `f` of the first `len` bytes of the file `p` (fewer at its end): the content policy of a page
  from its head. The disk reads one page head at a time in the process, so the memory that page
  heads take is one head. -/
  pageHead : System.FilePath → (len : Nat) → (f : ByteArray → String) → m String

/-- The size of the file to send in one piece, and of each read of a span (64 KiB). -/
def pieceBytes : Nat := 65536

/-- Reads at most `len` bytes of the file `p` from the byte `off`, in pieces of `pieceBytes`. -/
def readSpan (p : System.FilePath) (off len : Nat) : IO ByteArray := do
  let f ← Fd.openUser p
  try
    discard <| f.seek off
    let mut acc : ByteArray := .empty
    while acc.size < len do
      let b ← f.readSome (min pieceBytes (len - acc.size))
      if b.isEmpty then break
      acc := acc ++ b
    return acc
  finally f.close

/-- The disk. -/
def FS.disk : FS IO where
  realPath p := do try return some (← IO.FS.realPath p) catch _ => return none
  stat p := do try return some (← Ideil.Rt.IO.stat p).kind catch _ => return none
  size p := do try return (← Ideil.Rt.IO.stat p).size catch _ => return 0
  readRange := readSpan
  pageHead p len f := return f (← readSpan p 0 len)

/-- True if the real path `p` is inside the real root `root` (the root itself included). The check
is textual, on paths whose links are already resolved (`Ideil.Core.Path.within`). Thus `/site2` is
not inside `/site`. -/
def inside (root p : System.FilePath) : Bool := Ideil.Core.Path.within root.toString p.toString

/-- Where a path below the root lands, links resolved. -/
inductive Located where
  /-- A regular file at this real path, inside the root. -/
  | file (real : System.FilePath)
  /-- A directory inside the root. -/
  | dir
  /-- Its real path is outside the root (a link out of the site): refused (403). -/
  | outside
  /-- Nothing there, or neither a file nor a directory (404). -/
  | missing
deriving Repr, BEq, Inhabited

/-- Resolves `p` with `fs`, and makes sure that its real path is inside `root`. -/
def locate {m : Type → Type} [Monad m] (fs : FS m) (root p : System.FilePath) : m Located := do
  match ← fs.realPath p with
  | none => return .missing
  | some rp =>
    if !inside root rp then return .outside
    match ← fs.stat rp with
    | some .file => return .file rp
    | some .dir => return .dir
    | _ => return .missing

/-- The most bytes of a page that the server reads to find the inline scripts of its head for the
content policy (`inlineScriptHashes`): 16 MiB. A page whose head does not end in them gets a policy
that names no script. The largest head of the measured sites is 3.6 MB (the search page of the
manual). -/
def pageHeadMax : Nat := 16 * 1024 * 1024

/-- The range of `req` against a file of `size` bytes (`parseRange`). Only a `GET` has one
(RFC 9110: range handling is defined for `GET` only), so a `HEAD` gets the headers of the full
file. -/
def rangeOf (req : Request) (size : Nat) : Option (Option (Nat × Nat)) :=
  if req.method == "GET" then req.range?.bind (parseRange · size) else none

/-- The head of the answer to `req` for a file `name` of `size` bytes with the content policy `pol`,
and the span of the file that its body holds (`off`, `len`). The span is computed from the size
alone: no byte of the file is needed. It is empty for `HEAD` and for 416. -/
def fileHead (req : Request) (name : String) (size : Nat) (pol : String) :
    ByteArray × Nat × Nat :=
  let ct := contentType name
  let bodyless := req.method == "HEAD"
  match rangeOf req size with
  | some none =>
    ((head 416 "Range Not Satisfiable"
      [("Content-Range", s!"bytes */{size}"), ("Content-Length", "0")]).toUTF8, 0, 0)
  | some (some (a, b)) =>
    ((head 206 "Partial Content"
      [("Content-Type", ct), ("Content-Length", toString (b + 1 - a)),
       ("Content-Range", s!"bytes {a}-{b}/{size}"), ("Accept-Ranges", "bytes"),
       ("Cache-Control", "no-cache")] pol).toUTF8, a, if bodyless then 0 else b + 1 - a)
  | none =>
    ((head 200 "OK"
      [("Content-Type", ct), ("Content-Length", toString size),
       ("Accept-Ranges", "bytes"), ("Cache-Control", "no-cache")] pol).toUTF8, 0,
      if bodyless then 0 else size)

/-- The answer with the bytes `data` of the file `name` (its content type), held in memory. It obeys
`Range` and `HEAD`. Its content policy is `policy`, else `policyFor name data`. -/
def fileResponse (req : Request) (name : String) (data : ByteArray)
    (policy : Option String := none) : ByteArray :=
  let (h, off, len) := fileHead req name data.size (policy.getD (policyFor name data))
  h ++ data.extract off (off + len)

/-- The answer with the head and the span `(head, off, len)` that `fileHead` gives for the file at
the real path `rp`: the body is that span of the file, or nothing when the span is empty. -/
def fileReply (rp : System.FilePath) (x : ByteArray × Nat × Nat) : Reply :=
  { head := x.1, body := if x.2.2 == 0 then .bytes .empty else .file rp x.2.1 x.2.2 }

/-- The answer for the file at the real path `rp`, whose name is `name`. The function reads its size
from the metadata, and for a page the first `pageHeadMax` bytes for the content policy (when
`policy` does not give one). The body is the span of the file that `fileHead` selects; the server
sends it from the file. Thus a `HEAD`, a 416 and a range read no other byte of the file. -/
def fileAnswer {m : Type → Type} [Monad m] (fs : FS m) (req : Request) (name : String)
    (rp : System.FilePath) (policy : Option String := none) : m Reply := do
  let size ← fs.size rp
  let pol ← match policy with
    | some p => pure p
    | none =>
      if (contentType name).startsWith "text/html" then
        fs.pageHead rp (min size pageHeadMax) (policyFor name)
      else pure contentPolicy
  return fileReply rp (fileHead req name size pol)

/-- A 301 to `loc`. -/
def redirect (loc : String) : ByteArray :=
  (head 301 "Moved Permanently" [("Location", loc), ("Content-Length", "0")]).toUTF8

/-- The query that a redirect of the request target `target` keeps, with its `?`: a page such as the
manual's `find/` reads it. It is empty without one, and for a query with a character that a request
line or a header does not carry as it is (a blank, a control character, a character outside ASCII)
or with a `#`. -/
def redirectQuery (target : String) : String :=
  match target.splitOn "?" with
  | _ :: q :: more =>
    let query := "?".intercalate (q :: more)
    if query.all fun c => 32 < c.toNat && c.toNat < 127 && c != '#' then "?" ++ query else ""
  | _ => ""

/-- Which site of `site` the path segments `segs` are in. The result is its real root, the segments
that name it (`[]` without mounts, `[name]` for a mount) and the segments below it. It is `none`
when `site` has mounts and the first segment names none of them. -/
def mountOf (site : Site) (segs : List String) :
    Option (System.FilePath × List String × List String) :=
  if site.mounts.isEmpty then some (site.root, [], segs) else
  match segs with
  | name :: rest => (site.mounts.lookup name).map fun r => (r, [name], rest)
  | [] => none

/-- The response to `req` for `site`, read through `fs` (see `respond`). The function reads the
metadata, and for a page the first bytes, of the file it answers with. The body of a file is the
span that the server sends from it. The server refuses it (403) unless it is
`admitted` and below the token. A file is read only at a real path `inside` the root of its site
(`mountOf`). With mounts, `/<token>/` and `/<token>/index.html` are `site.index`, and a first
segment that names no mount gives 404. Below a folder of `site.strict` (compared on real paths, so
any letter case or link that reaches it counts), only its pages and its style sheet are served, with
`chapterPolicy`
(`chapterAnswer`). -/
def respond {m : Type → Type} [Monad m] (fs : FS m) (site : Site) (req : Request) :
    m Reply := do
  let text (code : Nat) (reason : String) := Reply.ofBytes (textResponse code reason req.method)
  if !admitted site req then return text 403 "Forbidden"
  if req.method != "GET" && req.method != "HEAD" then
    return text 405 "Method Not Allowed"
  let some target := stripToken site.token req.target
    | return text 403 "Forbidden"
  if target.isEmpty then return .ofBytes (redirect s!"/{site.token}/")
  let file (root : System.FilePath) (segs : List String) : System.FilePath :=
    segs.foldl (fun (p : System.FilePath) (x : String) => p / x) root
  let index := Reply.ofBytes (fileResponse req "index.html" site.index.toUTF8)
  -- a file below a release-written folder: only its pages and its sheet, with the strict policy
  let serveFile (rp : System.FilePath) (name : String) : m Reply := do
    match chapterAnswer site.strict rp with
    | some false => return text 403 "Forbidden"
    | some true => fileAnswer fs req name rp (some chapterPolicy)
    | none => fileAnswer fs req name rp
  match resolvePath target with
  | .forbidden => return text 403 "Forbidden"
  | .bad => return text 400 "Bad Request"
  | .dir segs _ =>
    if !site.mounts.isEmpty && segs.isEmpty then return index
    let some (root, _, rest) := mountOf site segs
      | return text 404 "Not Found"
    match ← locate fs root (file root (rest ++ ["index.html"])) with
    | .file rp => serveFile rp "index.html"
    | .outside => return text 403 "Forbidden"
    | _ => return text 404 "Not Found"
  | .file segs =>
    if !site.mounts.isEmpty && segs == ["index.html"] then return index
    let some (root, pre, rest) := mountOf site segs
      | return text 404 "Not Found"
    match ← locate fs root (file root rest) with
    | .dir =>
      return .ofBytes (redirect ("/" ++ site.token ++ "/" ++
        "/".intercalate ((pre ++ rest).map encodeSegment) ++ "/" ++ redirectQuery target))
    | .file rp => serveFile rp (segs.getLast?.getD "")
    | .outside => return text 403 "Forbidden"
    | .missing => return text 404 "Not Found"

/-- All the bytes of the answer `r`, its file span read through `fs`. The tests and the fuzz targets
compare whole answers with it; the server sends a file span in pieces instead (`sendReply`). -/
def Reply.toBytes {m : Type → Type} [Monad m] (fs : FS m) (r : Reply) : m ByteArray := do
  match r.body with
  | .bytes b => return r.head ++ b
  | .file p off len => return r.head ++ (← fs.readRange p off len)

/-- `respond`, with the whole answer as bytes (`Reply.toBytes`). -/
def respondBytes {m : Type → Type} [Monad m] (fs : FS m) (site : Site) (req : Request) :
    m ByteArray := do
  (← respond fs site req).toBytes fs

/-! ### The file an answer uses, opened once -/

/-- The real paths of the roots that `site` serves: its root, or the root of each mounted site. -/
def Site.roots (site : Site) : List System.FilePath :=
  if site.mounts.isEmpty then [site.root] else site.mounts.map (·.2)

/-- A file that an answer uses, open on `fd`: the real path that `respond` checked, and its size
from the open descriptor. -/
structure OpenFile where
  /-- The real path that `respond` checked (`locate`). -/
  path : System.FilePath
  /-- The open descriptor that every read of the answer uses. -/
  fd : Fd
  /-- The size of the open file (`fstat`). -/
  size : Nat

/-- Opens the file at the real path `rp` that `respond` checked, without following a link at its
end (`Fd.openNoFollow`). Then it checks the path of the open file itself (`Net.fdPath`) against
the roots `roots`: a link put into the path after the check cannot make the server read outside
them. It throws when the file is not a regular file or not inside a root. -/
def openInside (roots : List System.FilePath) (rp : System.FilePath) : IO OpenFile := do
  if let some k ← TestHooks.serveStandIn.get then k "open" rp
  let f ← Fd.openNoFollow rp
  try
    let st ← f.stat
    unless st.kind == .file do throw (IO.userError s!"{rp} is not a regular file")
    let real ← Net.fdPath f
    unless roots.any (inside · real) do
      throw (IO.userError s!"{rp} is not inside the site once it is open")
    return { path := rp, fd := f, size := st.size }
  catch e => f.close; throw e

/-- At most `len` bytes of the open file `f` from the byte `off`. A regular file gives them in one
read, into one array of `len` bytes; a shorter read is completed by further reads. -/
def readAt (f : Fd) (off len : Nat) : IO ByteArray := do
  discard <| f.seek off
  let mut acc ← f.readSome len
  while acc.size < len do
    let b ← f.readSome (len - acc.size)
    if b.isEmpty then break
    acc := acc ++ b
  return acc

/-- The lock that lets the process read one page head at a time (`FS.pageHead`), made on its first
use (`pageHeadLock`). -/
initialize pageHeadLockRef : IO.Ref (Option (Std.Mutex Unit)) ← IO.mkRef none

/-- The one lock of the process for page heads. The first caller makes it; a caller that made one
at the same moment as another takes the one that the reference kept, so all callers share one. -/
def pageHeadLock : IO (Std.Mutex Unit) := do
  if let some m ← pageHeadLockRef.get then return m
  let made ← Std.Mutex.new ()
  pageHeadLockRef.modifyGet fun o => match o with
    | some m => (m, o)
    | none => (made, some made)

/-- The file of `cur` when it is the file at `rp`. If not, the function closes the file of `cur`,
opens `rp` (`openInside`), and keeps it in `cur`. -/
def fileOf (roots : List System.FilePath) (cur : IO.Ref (Option OpenFile))
    (rp : System.FilePath) : IO OpenFile := do
  if let some f ← cur.get then
    if f.path == rp then return f
    f.fd.close
    cur.set none
  let f ← openInside roots rp
  cur.set (some f)
  return f

/-- The disk for one answer of `site`. The file that the answer uses is opened once
(`openInside`) and kept in `cur`: its size, the head of a page and the body all come from that one
descriptor. The page head is read under `pageHeadLock`. The caller closes the file of `cur`. -/
def FS.answer (site : Site) (cur : IO.Ref (Option OpenFile)) : FS IO where
  realPath := FS.disk.realPath
  stat := FS.disk.stat
  size p := return (← fileOf site.roots cur p).size
  readRange p off len := do readAt (← fileOf site.roots cur p).fd off len
  pageHead p len f := do
    let o ← fileOf site.roots cur p
    (← pageHeadLock).atomically (do return f (← readAt o.fd 0 len))

/-- The most connections served at the same time. The next one gets 503 and is closed. -/
def maxConns : Nat := 32

/-- The time a connection has to deliver its whole request head, in milliseconds. -/
def deadlineMs : Nat := 10000

/-- The largest request head read (bytes). -/
def maxHeadBytes : Nat := 65536

/-- The request head of connection `c`. The result is `none` when the head was not complete in `ms`
milliseconds, at any speed. The head is the bytes up to the first blank line (`CR LF CR LF`, found
in the bytes, whatever they are). Else it is what came before the peer closed, or before
`maxHeadBytes`. -/
partial def readHead (c : Fd) (ms : Nat := deadlineMs) : IO (Option ByteArray) := do
  let deadline := (← monoMs) + ms
  let rec go (acc : ByteArray) (from_ : Nat) : IO (Option ByteArray) := do
    if (findBytes acc "\r\n\r\n" from_).isSome || acc.size > maxHeadBytes then return some acc
    let now ← monoMs
    if now ≥ deadline then return none
    let ready ← Rt.poll #[(c, .input)] (deadline - now)
    if !ready.any id then return none
    let b ← c.readSome 8192
    if b.isEmpty then return some acc else go (acc ++ b) (acc.size - min acc.size 3)
  go .empty 0

/-- The answer to the bytes `raw` of a request head (`readHead`):

* 431 for a head longer than `maxHeadBytes` (its blank line included), with or without its end;
* 400 when it is not UTF-8 or not a request;
* else the answer of `respond` through `fs`; 404 when a file of the answer cannot be opened and
  checked (`openInside`). -/
def answerHead (site : Site) (raw : ByteArray) (fs : FS IO := FS.disk) : IO Reply := do
  let some stop := findBytes raw "\r\n\r\n" 0
    | if raw.size > maxHeadBytes then
        return .ofBytes (textResponse 431 "Request Header Fields Too Large" "GET")
      else return .ofBytes (textResponse 400 "Bad Request" "GET")
  if stop + 4 > maxHeadBytes then
    return .ofBytes (textResponse 431 "Request Header Fields Too Large" "GET")
  let some headTxt := String.fromUTF8? (raw.extract 0 stop)
    | return .ofBytes (textResponse 400 "Bad Request" "GET")
  match parseRequest headTxt with
  | some req =>
    try respond fs site req
    catch _ => return .ofBytes (textResponse 404 "Not Found" req.method)
  | none => return .ofBytes (textResponse 400 "Bad Request" "GET")

/-- Sends `len` bytes of the open file `f` from the byte `off` to the connection `c`, in pieces of
`pieceBytes`. Thus a span of any size takes one piece of memory. Before each piece, the function
stops when `stopped` is true. It also stops at the end of the file, when the file became shorter
after its size was read (the peer then gets fewer bytes than the head said). -/
def sendFileSpan (c : Fd) (f : Fd) (off len : Nat) (stopped : IO Bool) : IO Unit := do
  discard <| f.seek off
  let mut left := len
  while left > 0 do
    if ← stopped then return
    let b ← f.readSome (min pieceBytes left)
    if b.isEmpty then return
    c.writeAll b
    left := left - b.size

/-- Sends the answer `r` to the connection `c`: the head, then the body. A file span comes from the
file that `file` gives for its path (the descriptor that the answer opened). -/
def sendReply (c : Fd) (r : Reply) (stopped : IO Bool) (file : System.FilePath → IO OpenFile) :
    IO Unit := do
  c.writeAll r.head
  match r.body with
  | .bytes b => unless b.isEmpty do c.writeAll b
  | .file p off len => sendFileSpan c (← file p).fd off len stopped

/-- Serves one connection: reads the head (in `ms` milliseconds) and answers it (`answerHead`). A
head that is not complete in time gets no answer. When `stopped` is true after the head arrived,
the connection gets no answer, and the body of a file stops between two pieces. The caller closes
`c`. -/
def serveConn (site : Site) (c : Fd) (ms : Nat := deadlineMs) (stopped : IO Bool := pure false) :
    IO Unit := do
  let cur ← IO.mkRef (none : Option OpenFile)
  try
    if let some raw ← readHead c ms then
      unless ← stopped do
        sendReply c (← answerHead site raw (FS.answer site cur)) stopped
          (fileOf site.roots cur)
  catch _ => pure ()
  if let some f ← cur.get then f.fd.close

/-- A fresh path token: 16 random bytes as 32 lower-case hex digits. -/
def newToken : IO String := do
  let b ← IO.getRandomBytes 16
  return (b.foldl (fun acc x => acc ++ Ideil.Core.Hex.hexByteUpper x.toNat) "").toLower

/-- A server that runs. -/
structure Server where
  /-- The directory served, as given to `listen`. -/
  root : System.FilePath
  /-- The loopback port it listens on. -/
  port : Nat
  /-- The path token every URL of the site starts with. -/
  token : String
  /-- The sites under the token, as given to `listen` (`[]`: only `root`). -/
  mounts : List (String × System.FilePath) := []
  /-- The release-written folders, as given to `listen` (`Site.strict`). -/
  strict : List System.FilePath := []
  /-- The listening socket. The accept loop closes it after `stopRef` is set. -/
  listenFd : Fd
  /-- `Server.stop` sets it. The accept loop checks it every 200 ms and before each accept, and each
  connection checks it after its request head and between two pieces of a body. -/
  stopRef : IO.Ref Bool
  /-- The connections that the server serves now (at most `maxConns`), by descriptor. The lock
  makes three steps exclusive: the stop (the flag set and each connection shut down), the entry of
  an accepted connection (refused after the stop), and the exit of a connection (removed, then
  closed). Thus the stop never shuts down a descriptor that was closed and used again. -/
  conns : Std.Mutex (Std.HashSet UInt64)
  /-- The connections that the server serves now (at most `maxConns`). -/
  active : IO.Ref Nat
  /-- The accept loop's task. -/
  loop : Task (Except IO.Error Unit)

/-- `http://127.0.0.1:<port>/<token>/`: the base of every URL of the site. -/
def Server.url (s : Server) : String := s!"http://127.0.0.1:{s.port}/{s.token}/"

/-- Take a connection slot (`false`: all `maxConns` are in use). -/
private def takeSlot (active : IO.Ref Nat) : IO Bool :=
  active.modifyGet fun n => if n < maxConns then (true, n + 1) else (false, n)

/-- Serves `root` on `127.0.0.1:port` (`none`: a free port) under a new token. Each connection gets
`deadline` milliseconds for its request head (tests make it shorter). With `mounts` (name,
directory), the server serves those sites instead, each under `/<token>/<name>/`, and `index` at
`/<token>/` (`Site.mounts`). `root` then only names the server (`start`, `preferredPort`). The
folders `strict` that exist are the release-written ones (`Site.strict`, by their real paths). The
server is not registered under a key, so the caller stops it (`Server.stop`). Fails when `root` or
a mounted directory does not exist. -/
def listen (root : System.FilePath) (port? : Option Nat := none) (deadline : Nat := deadlineMs)
    (mounts : List (String × System.FilePath) := []) (index : String := "")
    (strict : List System.FilePath := []) : IO Server := do
  let some real ← FS.disk.realPath root | throw (IO.userError s!"no such directory: {root}")
  let mut reals := []
  for (name, dir) in mounts do
    let some r ← FS.disk.realPath dir | throw (IO.userError s!"no such directory: {dir}")
    reals := reals ++ [(name, r)]
  let mut stricts := []
  for d in strict do
    if let some r ← FS.disk.realPath d then stricts := stricts ++ [r]
  let token ← newToken
  let (fd, port) ← Net.listen (port?.getD 0)
  let site : Site := { root := real, port, token, mounts := reals, index, strict := stricts }
  let stopRef ← IO.mkRef false
  let conns ← Std.Mutex.new ({} : Std.HashSet UInt64)
  let active ← IO.mkRef 0
  let stopped : IO Bool := stopRef.get
  let loop ← IO.asTask (prio := .dedicated) do
    try
      while !(← stopRef.get) do
        let ready ← Rt.poll #[(fd, .input)] 200
        if ready.any id then
          repeat
            if ← stopRef.get then break
            -- any error but a connection gone (out of descriptors, of memory): wait, then again
            match ← (try Net.accept fd catch _ => do IO.sleep 100; pure none) with
            | some c =>
              -- entered under the lock, unless the server stopped meanwhile
              let entered ← conns.atomically do
                if ← stopRef.get then c.close; return false
                modify (·.insert c.fd)
                return true
              unless entered do break
              if ← takeSlot active then
                discard <| IO.asTask (prio := .dedicated) do
                  try serveConn site c deadline stopped
                  finally
                    conns.atomically do modify (·.erase c.fd); c.close
                    active.modify (· - 1)
              else
                try c.writeAll (textResponse 503 "Service Unavailable" "GET") catch _ => pure ()
                conns.atomically do modify (·.erase c.fd); c.close
            | none => break
    finally
      stopRef.set true
      fd.close
  return { root, port, token, mounts, strict, listenFd := fd, stopRef, conns, active, loop }

/-- Stops the server. After it returns, no connection is accepted, and no connection gets an answer
that it did not start to get: each connection that is open is shut down (`Net.shutdown`), so a
read or a write that waits on it returns at once, and its task closes it. The accept loop closes
the listening socket within 200 ms (`Server.stopped`). -/
def Server.stop (s : Server) : IO Unit :=
  s.conns.atomically do
    s.stopRef.set true
    for c in (← get) do Net.shutdown ⟨c⟩

/-- True when the stopped server `s` has no task left: its accept loop ended (the listening socket
is closed) and no connection is open. -/
def Server.stopped (s : Server) : IO Bool := do
  return (← IO.hasFinished s.loop) && (← s.active.get) == 0 &&
    (← s.conns.atomically get).isEmpty

/-- The process's site servers by key (`start`). -/
initialize servers : IO.Ref (Std.HashMap String Server) ← IO.mkRef {}

/-- The key of the IDEiL manual's server (Help: Documentation). -/
def docsKey : String := "docs"

/-- The port tried first for `root`, the same in each run (41000–48999, below the ephemeral range of
macOS). Thus the origin of a page stays the same across restarts. So does its `localStorage`
(the light or dark choice of the blueprint, the state of its sidebar). -/
def preferredPort (root : System.FilePath) : Nat := 41000 + (hash root.toString).toNat % 8000

/-- The server of `key` that serves `root` (with `mounts` and `index`, as for `listen`). It is the
server that runs, when it serves `root` with the same mounts. Else it is a new server, and the
old server of that key stops. The new server uses `preferredPort root`, or a free port when that
port is taken. A different process, or the server of a different key for the same root, can take
it.
The servers of other keys continue to run. -/
def start (root : System.FilePath) (key : String) (mounts : List (String × System.FilePath) := [])
    (index : String := "") (strict : List System.FilePath := []) : IO Server := do
  if let some s := (← servers.get)[key]? then
    if s.root == root && s.mounts == mounts && s.strict == strict && !(← s.stopRef.get) &&
        !(← IO.hasFinished s.loop) then
      return s
    s.stop
  let s ← try
      listen root (some (preferredPort root)) (mounts := mounts) (index := index) (strict := strict)
    catch _ => listen root (mounts := mounts) (index := index) (strict := strict)
  servers.modify (·.insert key s)
  return s

/-- The server of `key` that runs, if there is one. -/
def get? (key : String) : IO (Option Server) := do
  match (← servers.get)[key]? with
  | some s => return if (← s.stopRef.get) || (← IO.hasFinished s.loop) then none else some s
  | none => return none

/-- Stops the server of `key`, if there is one. The others continue to run. -/
def stop (key : String) : IO Unit := do
  if let some s := (← servers.get)[key]? then s.stop
  servers.modify (·.erase key)

/-- Stop every site server of the process (the editor quits). -/
def stopAll : IO Unit := do
  for (_, s) in (← servers.get).toList do s.stop
  servers.set {}

end Ideil.Project.Serve
