/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Path
import Ideil.Core.Url
import Ideil.Core.Invisible

/-!
# What a web tab's page may make IDEiL do, and how its location is shown

Pure decisions for the web tabs (`Ideil.UI.RunWebTab`, `Ideil.UI.RunWebJump`) and the terminal's
viewer (`IdeilGui.Main.viewerMain`), kept apart so that properties of them can be stated and
proved without the rest of the editor.

**The gate** (`WebGate`). A page can ask IDEiL for two things: a jump (a `lean:` / `ideil:` link,
which opens a file in the editor) and an external open (a link to another site, which opens the
system browser). Each is acted on only when IDEiL itself recorded a pointer press in that page in
the last `WebGate.pressWindowMs` (`WebGate.press`: the native view's `focus` event, sent for every
left press that lands in the page, or a scripted run's `web <id> click` step); the press is used
up by the action it allows, so one press allows one action. External opens are also limited per
tab: at most `WebGate.openLimit` in any `WebGate.openWindowMs`. Everything else is refused and
counted (`WebGate.refused`). The native side still drops the lean: navigations WebKit does not
mark as the user's (`blocked`), and treats an unknown answer as "not the user's"; this gate is
the decision, so a WebKit that stopped answering cannot make IDEiL act on a page script.

**The location** (`WebLocation.shown`). IDEiL's own sites (the manual and the blueprint, served
by `Ideil.Project.Serve` at `http://127.0.0.1:<port>/<token>/`) show the page's path in the site
(`/`, `/Chapter-One/#intro`), its path and fragment percent-decoded for display
(`WebLocation.forDisplay`: `/It's ü dir/` for `/It%27s%20%C3%BC%20dir/`); any other page shows its
whole address as it is. The toolbar, the tab name and the status messages about these pages all
show it. A part whose decoding fails, or would show a control character, one that changes the
text's direction or an invisible formatting character (any of which could make a path read as
another), is shown raw; the escapes of `/`,
`?`, `#` and `%` stay, so the decoded text names the same page. The tab keeps the real address:
Open in Browser and the history use it.

**Where a page comes from** (`WebSource`). A link of a page acts only when every page it may come
from allows it (`WebSource.allows`): `lean:scratch/`, which puts code where the Scratchpad's Run
runs it, only from a page of a book IDEiL bundles, served by its documentation server; `lean:decl`,
`lean:source` and `ideil:source`, which open a file in the editor, from any page one of IDEiL's own
servers serves (the manual, the books, a blueprint site, a site generated from code); nothing from
an internet page or a file. The books are the pages built with such links; a blueprint or a site
generated from code shows text from the project and its dependencies.

**Addresses a page asks for** (`WebScheme`). Outside IDEiL (the browser, the mail application) only
http, https and mailto addresses go (`WebScheme.outsideOk`); an address a page asks to open outside
its own navigation loads in the tab on the page's own origin and is refused for any other scheme
(`WebScheme.verdict`); a page's own navigation loads only http, https and `about:` pages, and,
from a local file the user opened, other local files (`WebScheme.navOk`).

## References

* `docs/research/round7/SECURITY.md` S-5, S-6; `docs/decisions/WP7-TR3-web-gate.md`.
-/

namespace Ideil.UI

/-- What a page asks IDEiL to do. -/
inductive WebAct where
  /-- A `lean:` / `ideil:` link: open a declaration or a source position in the editor. -/
  | jump
  /-- A link to another site: open it in the system browser. -/
  | openExternal
deriving Repr, BEq, DecidableEq, Inhabited

/-- The gate's answer to a page's request. -/
inductive WebVerdict where
  /-- Act on it. -/
  | allow
  /-- No press of IDEiL's own record in the page recently: refused. -/
  | noPress
  /-- An external open over the tab's limit: refused. -/
  | tooMany
deriving Repr, BEq, DecidableEq, Inhabited

/-- One web tab's (or the viewer's) record of presses and actions, on the shell clock in ms. -/
structure WebGate where
  /-- The last press in the page that no action has used yet. -/
  pressAt? : Option Nat := none
  /-- When the external opens of the last `openWindowMs` were allowed, newest first. -/
  opens : List Nat := []
  /-- How many requests of the page were refused (shown by the scripted runs' `webgate` probe). -/
  refused : Nat := 0
deriving Repr, BEq, DecidableEq, Inhabited

namespace WebGate

/-- How long after a press in the page a jump or an external open still counts as the user's
(ms): a link acts on the release, so a slow click needs some room. -/
def pressWindowMs : Nat := 2000

/-- At most this many external opens per tab in any `openWindowMs`. -/
def openLimit : Nat := 3

/-- The window of `openLimit` (ms). -/
def openWindowMs : Nat := 10000

/-- A press in the page at `now`. -/
def press (g : WebGate) (now : Nat) : WebGate := { g with pressAt? := some now }

/-- Whether an unused press lies at most `pressWindowMs` before `now` (and not after it). -/
def recent (g : WebGate) (now : Nat) : Bool :=
  match g.pressAt? with
  | some t => t ≤ now && now ≤ t + pressWindowMs
  | none => false

/-- The external opens that still count against the limit at `now`. -/
def recentOpens (g : WebGate) (now : Nat) : List Nat :=
  g.opens.filter fun t => t ≤ now && now < t + openWindowMs

/-- The answer to `a` at `now`, without changing the record. -/
def verdict (g : WebGate) (a : WebAct) (now : Nat) : WebVerdict :=
  if !g.recent now then .noPress else
  match a with
  | .jump => .allow
  | .openExternal => if (g.recentOpens now).length < openLimit then .allow else .tooMany

/-- The answer to `a` at `now` and the record after it: an allowed action uses the press up (an
external open is remembered for the limit); a refusal is counted, and one over the limit uses
the press up too. -/
def admit (g : WebGate) (a : WebAct) (now : Nat) : WebVerdict × WebGate :=
  match g.verdict a now with
  | .allow =>
    (.allow, { g with pressAt? := none,
                      opens := if a == .openExternal then now :: g.recentOpens now else g.opens })
  | .tooMany => (.tooMany, { g with pressAt? := none, refused := g.refused + 1 })
  | .noPress => (.noPress, { g with refused := g.refused + 1 })

/-- A request the native side already refused (a lean: navigation WebKit does not mark as the
user's): only counted. -/
def blocked (g : WebGate) : WebGate := { g with refused := g.refused + 1 }

/-- Whether a `jump` event's URL comes from the page (a `lean:` / `ideil:` link) rather than
from a native button (the detached window's `Lean`, which sends the page's own address). -/
def pageLink (url : String) : Bool :=
  let u := url.toLower
  u.startsWith "lean:" || u.startsWith "ideil:"

end WebGate

namespace WebLocation

open Ideil.Core.Path (withSlash)

/-- A character a decoded location never shows: a control character (C0, DEL, C1) or a character
the editor and every name mark (`Ideil.Core.Invisible.isFlagged`): one that changes the text's
direction (the Arabic letter mark, the left-to-right and right-to-left marks, the embeddings,
overrides and isolates) or one that shows as nothing or a blank (the zero-width and invisible
formatting characters, the soft hyphen, the line and paragraph separators, the fillers, the tags:
the set `Invisible.kind?` lists). -/
def unsafeChar (c : Char) : Bool :=
  let n := c.toNat
  n < 0x20 || (0x7F ≤ n && n ≤ 0x9F) || Ideil.Core.Invisible.isFlagged c

/-- A byte whose escape stays as it is in a decoded location: `/`, `?`, `#` and `%` would make the
text name another page (as browsers' address bars keep them). -/
def keptByte (b : Nat) : Bool := b == 0x2F || b == 0x3F || b == 0x23 || b == 0x25

/-- `cs` cut into chunks: the runs to decode (`false`, in order) and, between them, the escapes of
`keptByte` exactly as written (`true`); `run` is the reversed run read so far. Structural recursion
over the characters, so the cut can be reasoned about. -/
def chunksOf : List Char → List Char → List (Bool × String)
  | [], run => [(false, String.ofList run.reverse)]
  | '%' :: a :: b :: rest, run =>
    match Ideil.Core.Hex.hexVal? a, Ideil.Core.Hex.hexVal? b with
    | some x, some y =>
      if keptByte (x * 16 + y) then
        (false, String.ofList run.reverse) :: (true, String.ofList ['%', a, b]) :: chunksOf rest []
      else chunksOf (a :: b :: rest) ('%' :: run)
    | _, _ => chunksOf (a :: b :: rest) ('%' :: run)
  | c :: rest, run => chunksOf rest (c :: run)

/-- `part` (a path or a fragment) percent-decoded for display, the escapes of `keptByte` left as
they are; `none` when an escape is malformed, the bytes are not UTF-8, or the text would show an
`unsafeChar`. -/
def decodePart (part : String) : Option String :=
  (chunksOf part.toList []).foldlM (init := "") fun out (kept, t) =>
    if kept then some (out ++ t) else
    match Ideil.Core.Url.percentDecode t with
    | some d => if d.any unsafeChar then none else some (out ++ d)
    | none => none

/-- A page's address within its site (`path?query#fragment`) as shown: the path and the fragment
decoded (`decodePart`, each raw when that fails), the query as it is. -/
def forDisplay (rest : String) : String :=
  let (pq, frag?) := match rest.splitOn "#" with
    | p :: f :: more => (p, some ("#".intercalate (f :: more)))
    | _ => (rest, none)
  let (path, query?) := match pq.splitOn "?" with
    | p :: q :: more => (p, some ("?".intercalate (q :: more)))
    | _ => (pq, none)
  let dec (t : String) : String := (decodePart t).getD t
  dec path ++ ((query?.map ("?" ++ ·)).getD "") ++ ((frag?.map fun f => "#" ++ dec f).getD "")

/-- The location shown for `url` (toolbar, tab name, status messages): on one of IDEiL's own
sites (`bases`, each a server's base `http://127.0.0.1:<port>/<token>/`) the page's path in the
site, starting with `/`, decoded for display (`forDisplay`); any other page its whole address as
it is. -/
def shown (url : String) (bases : List String) : String :=
  match bases.find? fun b => !b.isEmpty && (url ++ "/").startsWith (withSlash b) with
  | some b =>
    let b := withSlash b
    if url.length < b.length then "/" else "/" ++ forDisplay (url.drop b.length).toString
  | none => url

end WebLocation

/-- Where a web tab's page comes from: what its `lean:` and `ideil:` links may make IDEiL do
(`WebSource.allows`). -/
inductive WebSource where
  /-- A page of a book IDEiL bundles, served by its documentation server: the pages built with
  "Open in Scratchpad" links (`lean:scratch/`). -/
  | book
  /-- Another page one of IDEiL's own servers serves: the manual, a project's blueprint site, a
  site generated from a project's code. -/
  | ownSite
  /-- Any other page: an internet page, a file, an address of any other scheme. -/
  | elsewhere
deriving Repr, BEq, DecidableEq, Inhabited

namespace WebSource

open Ideil.Core.Path (withSlash)

/-- The rest of `url` after base `b` (a server's base `http://127.0.0.1:<port>/<token>/`, matched
whole, token included), or `none` when `url` is not on it. -/
def under? (url b : String) : Option String :=
  if b.isEmpty then none else
  let b := withSlash b
  if (url ++ "/").startsWith b then some (url.drop b.length).toString else none

/-- Whether `rest` (an address below the documentation server's base) is a page of book `id`: its
path starts with `<id>/`, and no part of the path is, or decodes to, `.` or `..`. -/
def inBook (rest id : String) : Bool :=
  let path := ((rest.splitOn "#").headD "").splitOn "?" |>.headD ""
  let parts := path.splitOn "/"
  let dot (p : String) : Bool :=
    let d := (Ideil.Core.Url.percentDecode p).getD p
    d == "." || d == ".."
  !id.isEmpty && parts.length ≥ 2 && parts.headD "" == id && !parts.any dot

/-- Where page `url` comes from: on the documentation server's base `docs?`, a book of `books`
(the bundled books it serves, by their path below the base) or another page of IDEiL's own;
on one of the other servers' bases `sites`, IDEiL's own; anything else, elsewhere. -/
def of (url : String) (docs? : Option String) (books : List String) (sites : List String) :
    WebSource :=
  match docs?.bind (under? url) with
  | some rest => if books.any (inBook rest) then .book else .ownSite
  | none => if sites.any fun b => (under? url b).isSome then .ownSite else .elsewhere

/-- Whether a link of a page from `src` may act: `lean:scratch/` (`scratch`, which puts code where
the next Run runs it) only from a bundled book; `lean:decl`, `lean:source` and `ideil:source`
(which open a file in the editor) from any of IDEiL's own pages; nothing from elsewhere. -/
def allows (src : WebSource) (scratch : Bool) : Bool :=
  match src with
  | .book => true
  | .ownSite => !scratch
  | .elsewhere => false

end WebSource

/-- What IDEiL does with an address a page asked for outside the page (`WebScheme.verdict`). -/
inductive WebSchemeVerdict where
  /-- Load it in the tab: an http(s) address on the tab's own origin. -/
  | inTab
  /-- Hand it to the system (`/usr/bin/open`): an http, https or mailto address. -/
  | outside
  /-- Refuse it: any other scheme (`file:`, `data:`, a local application's scheme…). -/
  | refuse
deriving Repr, BEq, DecidableEq, Inhabited

namespace WebScheme

/-- The scheme of `url`, lower-case (`""`: none). -/
def schemeOf (url : String) : String :=
  match url.splitOn ":" with
  | s :: _ :: _ =>
    if !s.isEmpty && s.all (fun c => c.isAlphanum || c == '+' || c == '-' || c == '.') then
      s.toLower else ""
  | _ => ""

/-- Whether `url` is an http or https address. -/
def isHttp (url : String) : Bool := schemeOf url == "http" || schemeOf url == "https"

/-- The origin of an http(s) `url` (`scheme://host:port`, lower-case, the default port filled
in), `none` for any other address. -/
def origin? (url : String) : Option String :=
  if !isHttp url then none else
  let sch := schemeOf url
  let rest := (url.drop (sch.length + 3)).toString
  let auth := (rest.splitOn "/").headD "" |>.splitOn "?" |>.headD "" |>.splitOn "#" |>.headD ""
  let hostPort := (auth.splitOn "@").getLastD auth
  let (host, port) := match hostPort.splitOn ":" with
    | [h, p] => (h, if p.isEmpty then (if sch == "https" then "443" else "80") else p)
    | _ => (hostPort, if sch == "https" then "443" else "80")
  some s!"{sch}://{host.toLower}:{port}"

/-- Whether IDEiL may open `url` outside the page (the browser, the mail application): http,
https and mailto only. -/
def outsideOk (url : String) : Bool := isHttp url || schemeOf url == "mailto"

/-- What IDEiL does with address `url` that a page of tab `page` asked to open outside its own
navigation (a link elsewhere, a new window): on the page's own http(s) origin it loads in the tab;
another http, https or mailto address goes to the system; anything else is refused. -/
def verdict (url page : String) : WebSchemeVerdict :=
  match origin? url with
  | some o => if origin? page == some o then .inTab else .outside
  | none => if outsideOk url then .outside else .refuse

/-- Whether a page of tab `page` may navigate itself to `url` (the native side reports it and lets
it go on): http and https (another origin never gets here, it is reported as a link elsewhere),
`about:` (the empty and error pages), and, from a local file the user opened, another local file;
anything else (`data:`, `blob:`, a local application's scheme, a file from a web page) is
refused. -/
def navOk (url page : String) : Bool :=
  isHttp url || schemeOf url == "about" || (schemeOf url == "file" && schemeOf page == "file")

end WebScheme

end Ideil.UI
