/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Serve
import LeanTests.ServeHardening
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# The site server's content policy

The content policy every response of the loopback site server carries (`Serve.contentPolicy`),
run from `LeanTests/Gui.lean`'s `main`:

1. **The policy and the page's hashes**: the directives; the inline script elements in a page's
   head that run (no `src`, a script type), each hashed once over its text with its line ends as
   the parser leaves them, a start tag's quoted `>` honoured; data blocks and `src` scripts not
   hashed; a script element in the body not hashed (the head ends at the first `</head` or `<body`
   tag outside a script's text, a page without one gets no hash); the hashes the same as
   `sha256` / base64 computed elsewhere.
2. **Every response kind** (`respond` over the model disk of `LeanTests.ServeHardening`): a page,
   another file, a partial answer, an unsatisfiable range, a redirect, the refusals (a foreign
   `Host`, no token, `..`), a missing file, a method not allowed, a bad path, a mounted site's
   index, `HEAD`, the server's busy answer: each head carries exactly one policy, a page's with its
   hashes, every other one without.
3. **A real server**: the policy is on the wire (`curl`).
-/

namespace ServePolicy

open Ideil.Project.Serve
open LeanTests.Support (Check withTempDir)

/-- The base policy, as every answer that is not a page carries it. -/
def base : String := contentPolicy

/-- The response head of `b` (up to the blank line). -/
def headOf (b : ByteArray) : String :=
  ((Ideil.Rt.IO.decodeLossy b).splitOn "\r\n\r\n").headD ""

/-- The values of the `Content-Security-Policy` lines of a response head. -/
def policies (h : String) : List String :=
  (h.splitOn "\r\n").filterMap fun l =>
    if l.startsWith "Content-Security-Policy: " then some (l.drop 25).toString else none

/-! ## 1. The policy and the page's hashes -/

/-- A page with two inline scripts that run (one twice, one with CR LF line ends and an upper-case
tag whose quoted attribute holds `>`), an empty one, a `src` script and a data block. -/
def page : String :=
  "<!doctype html><html><head><script>document.title = 'a';</script>" ++
  "<SCRIPT data-x=\"a>b\" type=\"text/javascript\">var x = 1;\r\nvar y = 2;\r\n</SCRIPT>" ++
  "<script src=\"x.js\"></script><script type=\"application/json\">{\"a\": 1}</script>" ++
  "<script>document.title = 'a';</script><scripts>not one</scripts><script></script>" ++
  "</head><body onload=\"x()\"><a href=\"javascript:x()\">x</a></body></html>"

private def policyChecks (check : Check) : IO Unit := do
  check "serve: the content policy has its directives"
    (base == "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; " ++
      "script-src-attr 'none'; style-src 'self' 'unsafe-inline'; object-src 'none'; " ++
      "base-uri 'self'; form-action 'none'; frame-src 'none'; frame-ancestors 'none'") base
  check "policy: tag attributes (quoted, bare, without a value)"
    (tagAttrs " data-x=\"a>b\" TYPE='module' defer src=x.js" ==
      [("data-x", "a>b"), ("type", "module"), ("defer", ""), ("src", "x.js")]) ""
  check "policy: what runs inline (no src; no type, a JavaScript type, a module)"
    (runsInline [] && runsInline [("type", "text/javascript")] && runsInline [("type", "module")] &&
      !runsInline [("src", "a.js")] && !runsInline [("type", "application/json")]) ""
  let hs := inlineScriptHashes page.toUTF8
  check "policy: a page's inline scripts hashed once each, data blocks and src scripts not"
    (hs == ["'sha256-ZcptOWFAq+BNpRPTjP3XzxgDhN+mmVV23l+3H3PcmkE='",
            "'sha256-zJiaOQJvhmQKXuh0I/QNureHj4YmWdq3PesmKg1cr/E='",
            "'sha256-47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU='"]) s!"{hs}"
  check "policy: a page's policy names its hashes; another file's names none"
    (policyFor "index.html" page.toUTF8 == contentPolicy hs &&
      policyFor "a.css" page.toUTF8 == base && policyFor "x.html" .empty == base) ""
  -- only the head's scripts: a script element in the body gets no hash
  let extra := "<script>window.extra = 1;</script>"
  let withExtra := page.replace "<a href=" (extra ++ "<a href=")
  let tail := "<p>text</p>" ++ extra ++ "</body></html>"
  let mixed := inlineScriptHashes withExtra.toUTF8
  let extraHash := scriptHash extra.toUTF8 |>.replace "'" ""
  check "policy: only the head's inline scripts are hashed, one in the body is not"
    (mixed == hs && !(mixed.any (·.replace "'" "" == extraHash)) &&
      (inlineScriptHashes ("<head>" ++ extra ++ "</head><body>").toUTF8).length == 1)
    s!"{mixed}"
  check "policy: the head ends at </head or <body outside a script's text, case ignored"
    (inlineScriptHashes
        ("<html><HEAD><script>var s = '<body>';</script></HEAD >" ++ tail).toUTF8 ==
      [scriptHash "var s = '<body>';".toUTF8] &&
      inlineScriptHashes ("<script>a()</script><BODY class=x>" ++ tail).toUTF8 ==
        [scriptHash "a()".toUTF8] &&
      inlineScriptHashes ("<script>a()</script><bodyx><script>b()</script></head>" ++ tail).toUTF8
        == [scriptHash "a()".toUTF8, scriptHash "b()".toUTF8]) ""
  check "policy: a page without a head end gets no hash"
    (inlineScriptHashes "<script>a()</script><p>x</p>".toUTF8 == [] &&
      headEndIn "<p></head></p>".toUTF8 0 3 == none &&
      headEndIn "<p></head></p>".toUTF8 0 20 == some 3) ""

/-! ## 2. Every response kind -/

private def kindChecks (check : Check) : IO Unit := do
  let d0 := ServeHardening.disk
  let disk : ServeHardening.Disk := { d0 with
    real := d0.real ++ [("/s/a.css", "/s/a.css")]
    files := (d0.files.map fun (p, t) => if p == "/s/index.html" then (p, page) else (p, t)) ++
      [("/s/a.css", "<script>x</script>")] }
  let site : Site := { root := "/s", port := 7, token := "tok" }
  let ask (target : String) (method := "GET") (host := "127.0.0.1:7")
      (range? : Option String := none) (st := site) : String × List String :=
    let req : Request := { method, target, host? := some host, range? }
    let (b, _) := (respond disk.fs st req).run #[] |>.run
    (ServeHardening.code b, policies (headOf b))
  let pagePolicy := contentPolicy (inlineScriptHashes page.toUTF8)
  let cases : List (String × (String × List String) × String) := [
    ("a page", ask "/tok/", "200"), ("a page by HEAD", ask "/tok/" (method := "HEAD"), "200"),
    ("a part of a page", ask "/tok/index.html" (range? := some "bytes=0-9"), "206"),
    ("another file", ask "/tok/a.css", "200"),
    ("a link out of the site", ask "/tok/out.txt", "403"),
    ("an unsatisfiable range", ask "/tok/index.html" (range? := some "bytes=999999-"), "416"),
    ("a redirect", ask "/tok/sub", "301"), ("a foreign Host", ask "/tok/" (host := "e:7"), "403"),
    ("no token", ask "/index.html", "403"), ("a .. segment", ask "/tok/a/../b", "403"),
    ("a missing file", ask "/tok/none.css", "404"), ("POST", ask "/tok/" (method := "POST"), "405"),
    ("a bad path", ask "/tok/%zz", "400")]
  for (what, (c, ps), want) in cases do
    let isPage := what.startsWith "a page" || what.startsWith "a part"
    check s!"policy on every response: {what}"
      (c == want && ps == [if isPage then pagePolicy else base]) s!"{c} {ps}"
  let mounted := ask "/tok/" (st := { site with mounts := [("m", "/s")], index := page })
  check "policy on every response: a mounted site's index, with its hashes"
    (mounted == ("200", [pagePolicy])) s!"{mounted}"
  let busy := policies (headOf (textResponse 503 "Service Unavailable" "GET"))
  check "policy on every response: the server's busy answer" (busy == [base]) s!"{busy}"

/-! ## 3. A real server -/

private def wireChecks (check : Check) : IO Unit := withTempDir fun t => do
  let site := t / "site"
  IO.FS.createDirAll site
  IO.FS.writeFile (site / "index.html") page
  let srv ← listen site
  try
    let c ← Ideil.Rt.IO.spawnUngated
      { cmd := "/usr/bin/curl", args := #["-s", "--max-time", "5", "-D", "-", "-o", "/dev/null",
          srv.url], stderr := .null }
    let out ← match c.stdout? with | some f => f.readToEnd | none => pure .empty
    discard <| c.wait
    let ps := policies (Ideil.Rt.IO.decodeLossy out)
    check "policy on the wire: the page's policy with its hashes"
      (ps == [contentPolicy (inlineScriptHashes page.toUTF8)]) s!"{ps}"
  finally srv.stop

/-- Every check of the module. -/
def run (check : Check) : IO Unit := do
  policyChecks check
  kindChecks check
  wireChecks check

end ServePolicy
