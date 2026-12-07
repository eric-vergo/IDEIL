/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Serve
import LeanTests.WebTabs
import LeanTests.WebTabLinks
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Site server hardening

Who may read through the loopback site server (`Ideil.Project.Serve`), run from
`LeanTests/Gui.lean`'s `main`:

1. the pure checks: `hostOk`, `originOk`, `admitted`, `stripToken`, `inside`, the headers of
   `parseRequest`, the token's shape;
2. `respond` over a model file system (`FS` in a state monad that logs every read): a link out of
   the root is refused and never read, a link inside is served, the Host / Origin / token
   refusals read nothing;
3. a real server on a scratch site driven with `curl`: a link to a file outside the root and a
   link to a directory outside it are refused (403), a link inside is served; a foreign `Host`,
   a foreign `Origin`, `Sec-Fetch-Site: cross-site`, a missing and a wrong token are refused; the
   four encodings of `..` still 403; `localhost:<port>` and the server's own origin are answered;
4. the connection cap: with 32 idle connections open the next request gets 503, and once they
   close requests are answered again; a silent connection is dropped after the deadline.

The checks of part 3 and 4 use only `listen`, `Server.url` and `Server.port`, so they ran
unchanged against the server before the hardening, where each of them failed (SECURITY S-2, S-3).
-/

namespace ServeHardening

open Ideil.Project.Serve
open LeanTests.Support (Check withTempDir)

/-! ## 1. Pure checks -/

private def pureChecks (check : Check) : IO Unit := do
  check "hostOk: 127.0.0.1 and localhost on the port only"
    (hostOk 4100 "127.0.0.1:4100" && hostOk 4100 "LOCALHOST:4100" && !hostOk 4100 "evil.example" &&
      !hostOk 4100 "127.0.0.1:4101" && !hostOk 4100 "127.0.0.1" &&
      !hostOk 4100 "evil.example:4100") ""
  check "originOk: the server's own origins; null and others foreign"
    (originOk 4100 "http://127.0.0.1:4100" && originOk 4100 "http://localhost:4100" &&
      !originOk 4100 "null" && !originOk 4100 "http://evil.example" &&
      !originOk 4100 "https://127.0.0.1:4100") ""
  let site : Site := { root := "/s", port := 4100, token := "abc" }
  let r : Request := { method := "GET", target := "/abc/", host? := some "127.0.0.1:4100" }
  check "admitted: Host required, foreign Origin and cross-site refused"
    (admitted site r && !admitted site { r with host? := none } &&
      !admitted site { r with host? := some "evil.example:4100" } &&
      !admitted site { r with origin? := some "http://evil.example" } &&
      admitted site { r with origin? := some "http://127.0.0.1:4100" } &&
      !admitted site { r with fetchSite? := some "cross-site" } &&
      admitted site { r with fetchSite? := some "same-origin" } &&
      admitted site { r with fetchSite? := some "none" }) ""
  check "serve: stripToken removes the access token from a path"
    (stripToken "abc" "/abc/x/y.html" == some "/x/y.html" && stripToken "abc" "/abc" == some "" &&
      stripToken "abc" "/abcd/x" == none && stripToken "abc" "/x" == none &&
      stripToken "abc" "/" == none && stripToken "" "/x" == none) ""
  check "inside: the root, below it; not a sibling with the same prefix"
    (inside "/s" "/s" && inside "/s" "/s/a/b" && !inside "/s" "/s2/a" && !inside "/s" "/etc" &&
      !inside "/s" "/") ""
  check "parseRequest reads Host, Origin, Sec-Fetch-Site"
    (parseRequest
      "GET /x HTTP/1.1\r\nHost: h:1\r\norigin: http://o\r\nSec-Fetch-Site: cross-site" ==
      some { method := "GET", target := "/x", host? := some "h:1", origin? := some "http://o",
             fetchSite? := some "cross-site" }) ""
  let t1 ← newToken
  let t2 ← newToken
  check "newToken: 32 lower-case hex digits, a fresh one each time"
    (t1.length == 32 && t1.all (fun c => c.isDigit || ('a' ≤ c && c ≤ 'f')) && t1 != t2) t1

/-! ## 2. `respond` over a model file system -/

/-- A model disk: the real path of every existing path, the directories, the files' text. -/
structure Disk where
  /-- `(path, its real path)` for every path that exists. -/
  real : List (String × String)
  /-- The directories (real paths). -/
  dirs : List String
  /-- The files (real paths) and their text. -/
  files : List (String × String)

/-- The model's file system: reads are logged in the state. -/
def Disk.fs (d : Disk) : FS (StateM (Array String)) where
  realPath p := pure ((d.real.lookup p.toString).map System.FilePath.mk)
  stat p := pure <| if d.dirs.contains p.toString then some .dir
    else if (d.files.lookup p.toString).isSome then some .file else none
  read p := do
    modify (·.push p.toString)
    pure ((d.files.lookup p.toString).getD "").toUTF8

/-- A site `/s` holding `index.html`, `in.html → index.html`, `out.txt → /secret/key.txt` and the
directory link `od → /secret`. -/
def disk : Disk where
  real := [("/s", "/s"), ("/s/index.html", "/s/index.html"), ("/s/in.html", "/s/index.html"),
    ("/s/out.txt", "/secret/key.txt"), ("/s/od", "/secret"), ("/s/od/index.html",
      "/secret/index.html"), ("/s/sub", "/s/sub"), ("/s/sub/index.html", "/s/sub/index.html")]
  dirs := ["/s", "/s/sub", "/secret"]
  files := [("/s/index.html", "INDEX"), ("/secret/key.txt", "SECRET"),
    ("/secret/index.html", "SECRET INDEX"), ("/s/sub/index.html", "SUB")]

/-- The status code of a response. -/
def code (b : ByteArray) : String :=
  ((Ideil.Rt.IO.decodeLossy b).splitOn " ").drop 1 |>.headD ""

private def modelChecks (check : Check) : IO Unit := do
  let site : Site := { root := "/s", port := 7, token := "tok" }
  let ask (target : String) (host := "127.0.0.1:7") (origin? : Option String := none) :
      String × Array String :=
    let req : Request := { method := "GET", target, host? := some host, origin? }
    let (b, reads) := (respond disk.fs site req).run #[] |>.run
    (code b, reads)
  check "model: the index, a link inside the root served"
    (ask "/tok/" == ("200", #["/s/index.html"]) &&
      ask "/tok/in.html" == ("200", #["/s/index.html"]))
    s!"{ask "/tok/"} {ask "/tok/in.html"}"
  check "model: a link to a file outside the root → 403, nothing read"
    (ask "/tok/out.txt" == ("403", #[])) s!"{ask "/tok/out.txt"}"
  check "model: a link to a directory outside the root → 403, nothing read"
    (ask "/tok/od/" == ("403", #[]) && ask "/tok/od" == ("403", #[]))
    s!"{ask "/tok/od/"} {ask "/tok/od"}"
  check "model: a directory inside → 301 below the token, then its index"
    (ask "/tok/sub" == ("301", #[]) && ask "/tok/sub/" == ("200", #["/s/sub/index.html"]) &&
      ask "/tok" == ("301", #[])) ""
  check "model: wrong Host, foreign Origin, no or wrong token → 403, nothing read"
    (ask "/tok/" (host := "evil.example") == ("403", #[]) &&
      ask "/tok/" (origin? := some "http://evil.example") == ("403", #[]) &&
      ask "/index.html" == ("403", #[]) && ask "/tak/index.html" == ("403", #[])) ""

/-! ## 3. A real server -/

/-- `curl` with a status code only (`-o /dev/null -w %{http_code}`), extra headers first. -/
def status (url : String) (extra : Array String := #[]) : IO String := do
  let c ← Ideil.Rt.IO.spawnUngated
    { cmd := "/usr/bin/curl", args := #["-s", "--path-as-is", "--max-time", "5", "-o",
        "/dev/null", "-w", "%{http_code}"] ++ extra ++ #[url], stderr := .null }
  let out ← match c.stdout? with | some f => f.readToEnd | none => pure .empty
  discard <| c.wait
  return Ideil.Rt.IO.decodeLossy out

/-- A scratch site under `t`: `site/index.html`, `site/in.html → index.html`,
`site/out.txt → outside/key.txt`, `site/od → outside` (a directory with an `index.html`). -/
def mkSite (t : System.FilePath) : IO System.FilePath := do
  let site := t / "site"
  let out := t / "outside"
  IO.FS.createDirAll site
  IO.FS.createDirAll out
  IO.FS.writeFile (site / "index.html") "SITE INDEX"
  IO.FS.writeFile (out / "key.txt") "OUTSIDE SECRET"
  IO.FS.writeFile (out / "index.html") "OUTSIDE INDEX"
  WebTabLinks.symlink "index.html" (site / "in.html")
  WebTabLinks.symlink (out / "key.txt") (site / "out.txt")
  WebTabLinks.symlink out (site / "od")
  return site

/-- Remove the links of `mkSite` (so the temporary directory's removal never follows them). -/
def rmLinks (site : System.FilePath) : IO Unit := do
  for l in ["in.html", "out.txt", "od"] do
    try IO.FS.removeFile (site / l) catch _ => pure ()

private def serverChecks (check : Check) : IO Unit := withTempDir fun t => do
  let site ← mkSite t
  let srv ← listen site
  try
    let base := srv.url
    let host := s!"127.0.0.1:{srv.port}"
    check "serve: the index and a link inside the root → 200"
      ((← status base) == "200" && (← status (base ++ "in.html")) == "200") base
    let c1 ← status (base ++ "out.txt")
    check "serve: a link to a file outside the root → 403" (c1 == "403") c1
    let c2 ← status (base ++ "od/")
    let c2b ← status (base ++ "od/index.html")
    let c2c ← status (base ++ "od")
    check "serve: a link to a directory outside the root → 403"
      (c2 == "403" && c2b == "403" && c2c == "403") s!"{c2} {c2b} {c2c}"
    let c3 ← status base #["-H", "Host: evil.example"]
    let c3b ← status base #["-H", s!"Host: evil.example:{srv.port}"]
    check "serve: a foreign Host → 403" (c3 == "403" && c3b == "403") s!"{c3} {c3b}"
    let c4 ← status base #["-H", s!"Host: localhost:{srv.port}"]
    check "serve: Host localhost:<port> → 200" (c4 == "200") c4
    let c5 ← status base #["-H", "Origin: http://evil.example"]
    let c5b ← status base #["-H", "Sec-Fetch-Site: cross-site"]
    let c5c ← status base #["-H", s!"Origin: http://{host}"]
    check "serve: a foreign Origin or a cross-site fetch → 403, the own origin → 200"
      (c5 == "403" && c5b == "403" && c5c == "200") s!"{c5} {c5b} {c5c}"
    let c6 ← status s!"http://{host}/index.html"
    let c6b ← status s!"http://{host}/"
    let c6c ← status s!"http://{host}/0123456789abcdef0123456789abcdef/index.html"
    check "serve: a missing or wrong path token → 403"
      (c6 == "403" && c6b == "403" && c6c == "403") s!"{c6} {c6b} {c6c}"
    let enc ← ["%2e%2e/%2e%2e/etc/passwd", "..%2f..%2fetc/passwd", "a/..%2f..%2fetc/passwd",
      "%2F..%2F..%2Fetc/passwd"].mapM fun p => status (base ++ p)
    check "serve: the four encodings of .. still 403" (enc.all (· == "403")) s!"{enc}"
  finally
    srv.stop
    rmLinks site

/-! ## 4. The connection cap and the deadline -/

/-- `n` idle connections to `port` (`nc` with its input held open: it sends nothing). -/
def idleConns (port n : Nat) : IO (Array Ideil.Rt.IO.Child) :=
  (Array.range n).mapM fun _ => Ideil.Rt.IO.spawnUngated
    { cmd := "/usr/bin/nc", args := #["127.0.0.1", toString port], stdin := .piped,
      stdout := .null, stderr := .null }

/-- Ask `url` until the answer is `want` or `ms` milliseconds passed; the last answer. -/
def statusUntil (url want : String) (ms : Nat) : IO String := do
  let last ← IO.mkRef ""
  LeanTests.Support.waitUntil (stepMs := 100) (limitMs := ms) do
    last.set (← status url)
    return (← last.get) == want
  last.get

/-- Wait until `srv` serves `n` connections, at most `ms` milliseconds: the check `name` through
`check` holds when it did (`waitCheck`). -/
def waitActive (check : Check) (name : String) (srv : Server) (n ms : Nat) : IO Unit :=
  LeanTests.Support.waitCheck check name (do return (← srv.active.get) == n) ms (stepMs := 20)

/-- Kill and reap the `nc` children. -/
def stopAll (cs : Array Ideil.Rt.IO.Child) : IO Unit := do
  for c in cs do try c.kill catch _ => pure ()
  for c in cs do try discard c.wait catch _ => pure ()

private def capChecks (check : Check) : IO Unit := withTempDir fun t => do
  let site ← mkSite t
  try
    let srv ← listen site
    let ncs ← idleConns srv.port 32
    try
      -- the 32 connections are accepted within a moment; the request after them is the 33rd
      let c1 ← statusUntil srv.url "503" 5000
      check "serve: with 32 idle connections open the 33rd is refused (503)"
        (c1 == "503") c1
    finally
      stopAll ncs
    let c2 ← statusUntil srv.url "200" 5000
    check "serve: once they close, requests are answered again" (c2 == "200") c2
    srv.stop
    -- a connection that sends nothing holds its slot only until the deadline
    let srv2 ← listen site (deadline := 300)
    let one ← idleConns srv2.port 1
    waitActive check "serve: a silent connection is served" srv2 1 3000
    waitActive check "serve: a silent connection is dropped after the request deadline" srv2 0 3000
    stopAll one
    srv2.stop
  finally
    rmLinks site

/-! ## 5. The request head's end, `nosniff`, a trickling client -/

/-- The answer of the server at `port` to the bytes `req` sent at once by `nc` (its first line),
and how long it took. -/
def rawAnswer (port : Nat) (req : ByteArray) : IO (String × LeanTests.Support.Span) :=
  LeanTests.Support.timeOf do
  let c ← Ideil.Rt.IO.spawnUngated
    { cmd := "/usr/bin/nc", args := #["127.0.0.1", toString port], stdin := .piped,
      stderr := .null }
  if let some i := c.stdin? then
    i.writeAll req
    i.close
  let out ← match c.stdout? with | some f => f.readToEnd | none => pure .empty
  discard <| c.wait
  return ((Ideil.Rt.IO.decodeLossy out).splitOn "\r\n").headD ""

private def headChecks (check : Check) : IO Unit := withTempDir fun t => do
  let site ← mkSite t
  try
    let srv ← listen site
    let tok := srv.token
    let bad := s!"GET /{tok}/ HTTP/1.1\r\nHost: 127.0.0.1\r\nX: ".toUTF8.push 0xff ++
      "\r\n\r\n".toUTF8
    let (l1, ms1) ← rawAnswer srv.port bad
    check "serve: a request head that is not UTF-8 gets 400" (l1.startsWith "HTTP/1.1 400") l1
    LeanTests.Support.loadBoundTime check
      "serve: a request head that is not UTF-8 gets 400 at once, not after the deadline \
        (within 3 s)" ms1 (.ofMs 3000) (strict := true)
    let long := s!"GET /{tok}/ HTTP/1.1\r\nX: {String.ofList (List.replicate 70000 'a')}".toUTF8
    let (l2, _) ← rawAnswer srv.port long
    check "serve: a head longer than 64 KiB without its end gets 431"
      (l2.startsWith "HTTP/1.1 431") l2
    -- a head a little over 64 KiB whose end arrives in the same reads: 431 too
    let host := s!"GET /{tok}/ HTTP/1.1\r\nHost: 127.0.0.1:{srv.port}\r\nX: "
    let pad (n : Nat) : ByteArray :=
      (host ++ String.ofList (List.replicate (n - host.length - 4) 'a') ++ "\r\n\r\n").toUTF8
    let (l4, _) ← rawAnswer srv.port (pad (maxHeadBytes + 100))
    check "serve: a head a little over 64 KiB with its end is 431, not answered"
      (l4.startsWith "HTTP/1.1 431") l4
    let st : Site := { root := ← IO.FS.realPath site, port := srv.port, token := tok }
    let atLimit ← answerHead st (pad maxHeadBytes)
    let over ← answerHead st (pad (maxHeadBytes + 1))
    let first (b : ByteArray) : String := ((Ideil.Rt.IO.decodeLossy b).splitOn "\r\n").headD ""
    check "serve: a head of exactly 64 KiB, its blank line included, is read; one byte more is 431"
      (!(first atLimit).startsWith "HTTP/1.1 431" && (first over).startsWith "HTTP/1.1 431")
      s!"{first atLimit} / {first over}"
    let (l3, _) ← rawAnswer srv.port
      s!"GET /{tok}/ HTTP/1.1\r\nHost: 127.0.0.1:{srv.port}\r\n\r\n".toUTF8
    check "serve: a good head is still answered" (l3.startsWith "HTTP/1.1 200") l3
    -- nosniff on every kind of answer
    let hdr ← Ideil.Rt.IO.spawnUngated
      { cmd := "/usr/bin/curl", args := #["-s", "-D", "-", "-o", "/dev/null", "--max-time", "5",
          srv.url], stderr := .null }
    let hs ← match hdr.stdout? with | some f => f.readToEnd | none => pure .empty
    discard <| hdr.wait
    check "serve: a page's answer carries X-Content-Type-Options: nosniff"
      (((Ideil.Rt.IO.decodeLossy hs).splitOn "X-Content-Type-Options: nosniff").length == 2) ""
    check "serve: so do the short answers (403, 404, 400) and a redirect"
      ([textResponse 404 "Not Found" "GET", textResponse 400 "Bad Request" "GET",
        redirect "/x/"].all fun b =>
          ((Ideil.Rt.IO.decodeLossy b).splitOn "X-Content-Type-Options: nosniff").length == 2) ""
    srv.stop
    -- a client that sends a byte every 100 ms: dropped at the whole head's deadline (300 ms),
    -- which a timeout per read would never reach
    let srv2 ← listen site (deadline := 300)
    let c ← Ideil.Rt.IO.spawnUngated
      { cmd := "/usr/bin/nc", args := #["127.0.0.1", toString srv2.port], stdin := .piped,
        stdout := .null, stderr := .null }
    -- the client sends a byte every 100 ms for six seconds, so a deadline of each read never ends
    -- it: the server drops it while it still sends (the state, not a measured time, decides)
    let stopTrickle ← IO.mkRef false
    let sentAll ← IO.mkRef false
    let trickle ← IO.asTask (prio := .dedicated) do
      let head := "GET /trickle HTTP/1.1\r\nX-Slow: " ++ String.ofList (List.replicate 40 'a')
      for b in head.toUTF8 do
        if ← stopTrickle.get then return
        if let some i := c.stdin? then try i.writeAll (ByteArray.empty.push b) catch _ => return
        IO.sleep 100
      sentAll.set true
    waitActive check "serve: a trickling client is served" srv2 1 3000
    waitActive check "serve: a trickling client is dropped" srv2 0 30000
    let whileSending := !(← sentAll.get)
    stopTrickle.set true
    discard <| IO.wait trickle
    stopAll #[c]
    check "serve: a client trickling a byte every 100 ms is dropped at the 300 ms deadline of \
      the whole head, while it still sends" whileSending s!"{whileSending}"
    srv2.stop
  finally
    rmLinks site

/-- The hardening checks. -/
def run (check : Check) : IO Unit := do
  pureChecks check
  modelChecks check
  serverChecks check
  capChecks check
  headChecks check

end ServeHardening
