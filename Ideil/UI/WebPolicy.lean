/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Path
import Ideil.Core.Url
import Ideil.Core.Invisible

/-!
# What the page of a web tab can make IDEiL do, and how its location is shown

Pure decisions for the web tabs (`Ideil.UI.RunWebTab`, `Ideil.UI.RunWebJump`) and the viewer of the
terminal (`IdeilGui.Main.viewerMain`). They are kept apart, so that their properties can be stated
and proved without the rest of the editor.

**The gate** (`WebGate`). A page can ask IDEiL for two things:

* a jump (a `lean:` or `ideil:` link, which opens a file in the editor);
* an external open (a link to another site, which opens the system browser).

IDEiL acts on each only when IDEiL itself recorded a pointer press in that page in the last
`WebGate.pressWindowMs` (`WebGate.press`). The press is the `focus` event of the native view, sent
for each left press in the page. Or it is the `web <id> click` step of a scripted run. The action
that the press permits uses the press, so one press permits one action.

External opens are also limited for each tab: at most `WebGate.openLimit` in any
`WebGate.openWindowMs`. All other requests are refused and counted (`WebGate.refused`).

The native side still drops the `lean:` navigations that WebKit does not mark as the user's
(`blocked`). It takes an unknown answer as "not the user's". This gate is the decision, so a WebKit
that stops to answer cannot make IDEiL act on a page script.

**The location** (`WebLocation.shown`). IDEiL's own sites show the path of the page in the site
(`/`, `/Chapter-One/#intro`). These are the manual and the blueprint, served by
`Ideil.Project.Serve` at `http://127.0.0.1:<port>/<token>/`. Its path and fragment are
percent-decoded for display (`WebLocation.forDisplay`: `/It's ü dir/` for
`/It%27s%20%C3%BC%20dir/`). Any other page shows its whole address as it is. The toolbar, the tab
name and the status messages about these pages all show it.

A part is shown raw when its decode fails, or when it will show one of these characters:

* a control character;
* a character that changes the direction of the text;
* an invisible formatting character.

Any of these can make a path read as another. The escapes of `/`, `?`, `#` and `%` stay, so the
decoded text names the same page. The tab keeps the real address, which Open in Browser and the
history use.

**Where a page comes from** (`WebSource`). A link of a page acts only when each page from which it
can come permits it (`WebSource.allows`):

* `lean:scratch/`, which puts code where the Run of the Scratchpad runs it, only from a page of a
  book that IDEiL bundles. Its documentation server serves that page.
* `lean:decl`, `lean:source` and `ideil:source`, which open a file in the editor, from any page that
  one of IDEiL's own servers serves. These are the manual, the books, a blueprint site and a
  site generated from code.
* nothing from an internet page or a file.

The books are the pages built with such links. A blueprint or a site generated from code shows text
from the project and its dependencies.

**Addresses for which a page asks** (`WebScheme`):

* Only http, https and mailto addresses go outside IDEiL (the browser, the mail application)
  (`WebScheme.outsideOk`).
* A page can ask to open an address outside its own navigation. That address loads in the tab when
  it is on the page's own origin. For any other scheme, it is refused (`WebScheme.verdict`).
* A page's own navigation loads only http, https and `about:` pages. From a local file that the
  user opened, it also loads other local files (`WebScheme.navOk`).

## References

* `docs/SECURITY.md` S-5, S-6;
* `docs/design/site-server.md`.
-/

namespace Ideil.UI

/-- What a page asks IDEiL to do. -/
inductive WebAct where
  /-- A `lean:` or `ideil:` link: open a declaration or a source position in the editor. -/
  | jump
  /-- A link to another site: open it in the system browser. -/
  | openExternal
deriving Repr, BEq, DecidableEq, Inhabited

/-- The answer of the gate to a request of a page. -/
inductive WebVerdict where
  /-- Act on it. -/
  | allow
  /-- No press in the page recently in IDEiL's own record: refused. -/
  | noPress
  /-- An external open over the limit of the tab: refused. -/
  | tooMany
deriving Repr, BEq, DecidableEq, Inhabited

/-- The record of presses and actions of one web tab (or of the viewer), on the clock of the shell
in ms. -/
structure WebGate where
  /-- The last press in the page that no action has used yet. -/
  pressAt? : Option Nat := none
  /-- When the external opens of the last `openWindowMs` were permitted, newest first. -/
  opens : List Nat := []
  /-- How many requests of the page were refused (shown by the `webgate` probe of the scripted
  runs). -/
  refused : Nat := 0
deriving Repr, BEq, DecidableEq, Inhabited

namespace WebGate

/-- How long after a press in the page a jump or an external open still counts as the user's (ms). A
link acts on the release, so a slow click must have some room. -/
def pressWindowMs : Nat := 2000

/-- At most this many external opens for each tab in any `openWindowMs`. -/
def openLimit : Nat := 3

/-- The window of `openLimit` (ms). -/
def openWindowMs : Nat := 10000

/-- A press in the page at `now`. -/
def press (g : WebGate) (now : Nat) : WebGate := { g with pressAt? := some now }

/-- True if an unused press is at most `pressWindowMs` before `now` (and not after it). -/
def recent (g : WebGate) (now : Nat) : Bool :=
  match g.pressAt? with
  | some t => t ≤ now && now ≤ t + pressWindowMs
  | none => false

/-- The external opens that still count against the limit at `now`. -/
def recentOpens (g : WebGate) (now : Nat) : List Nat :=
  g.opens.filter fun t => t ≤ now && now < t + openWindowMs

/-- The answer to `a` at `now`. The record does not change. -/
def verdict (g : WebGate) (a : WebAct) (now : Nat) : WebVerdict :=
  if !g.recent now then .noPress else
  match a with
  | .jump => .allow
  | .openExternal => if (g.recentOpens now).length < openLimit then .allow else .tooMany

/-- The answer to `a` at `now`, and the record after it. A permitted action uses the press (an
external open is kept for the limit). A refusal is counted, and a refusal over the limit also uses
the press. -/
def admit (g : WebGate) (a : WebAct) (now : Nat) : WebVerdict × WebGate :=
  match g.verdict a now with
  | .allow =>
    (.allow, { g with pressAt? := none,
                      opens := if a == .openExternal then now :: g.recentOpens now else g.opens })
  | .tooMany => (.tooMany, { g with pressAt? := none, refused := g.refused + 1 })
  | .noPress => (.noPress, { g with refused := g.refused + 1 })

/-- A request that the native side already refused (a `lean:` navigation that WebKit does not mark
as the user's). It is only counted. -/
def blocked (g : WebGate) : WebGate := { g with refused := g.refused + 1 }

/-- True if the URL of a `jump` event comes from the page (a `lean:` or `ideil:` link), not from a
native button. That button is the `Lean` of the detached window, which sends the page's own address.
-/
def pageLink (url : String) : Bool :=
  let u := url.toLower
  u.startsWith "lean:" || u.startsWith "ideil:"

end WebGate

namespace WebLocation

open Ideil.Core.Path (withSlash)

/-- True if `c` is a character that a decoded location never shows:

* a control character (C0, DEL, C1);
* a character that the editor and each name mark (`Ideil.Core.Invisible.isFlagged`).

The marked characters are of two kinds:

* characters that change the direction of the text: the Arabic letter mark, the left-to-right and
  right-to-left marks, the embeddings, overrides and isolates;
* characters that show as nothing or a blank (the set that `Invisible.kind?` lists). These are the
  zero-width and invisible formatting characters, the soft hyphen, the line and paragraph
  separators, the fillers and the tags. -/
def unsafeChar (c : Char) : Bool :=
  let n := c.toNat
  n < 0x20 || (0x7F ≤ n && n ≤ 0x9F) || Ideil.Core.Invisible.isFlagged c

/-- True if `b` is a byte whose escape stays as it is in a decoded location: `/`, `?`, `#` and `%`.
A decode of these will make the text name another page (the address bars of browsers also keep
them). -/
def keptByte (b : Nat) : Bool := b == 0x2F || b == 0x3F || b == 0x23 || b == 0x25

/-- `cs` cut into chunks: the runs to decode (`false`, in order) and, between them, the escapes of
`keptByte` exactly as written (`true`). `run` is the reversed run read so far. This is structural
recursion over the characters, so the cut can be reasoned about. -/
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

/-- `part` (a path or a fragment) percent-decoded for display, with the escapes of `keptByte` left
as they are. The value is `none` when an escape is malformed, when the bytes are not UTF-8, or when
the text will show an `unsafeChar`. -/
def decodePart (part : String) : Option String :=
  (chunksOf part.toList []).foldlM (init := "") fun out (kept, t) =>
    if kept then some (out ++ t) else
    match Ideil.Core.Url.percentDecode t with
    | some d => if d.any unsafeChar then none else some (out ++ d)
    | none => none

/-- The address of a page inside its site (`path?query#fragment`) as shown. The path and the
fragment are decoded (`decodePart`, each raw when that fails), and the query stays as it is. -/
def forDisplay (rest : String) : String :=
  let (pq, frag?) := match rest.splitOn "#" with
    | p :: f :: more => (p, some ("#".intercalate (f :: more)))
    | _ => (rest, none)
  let (path, query?) := match pq.splitOn "?" with
    | p :: q :: more => (p, some ("?".intercalate (q :: more)))
    | _ => (pq, none)
  let dec (t : String) : String := (decodePart t).getD t
  dec path ++ ((query?.map ("?" ++ ·)).getD "") ++ ((frag?.map fun f => "#" ++ dec f).getD "")

/-- The location shown for `url` (toolbar, tab name, status messages):

* on one of IDEiL's own sites (`bases`, each the base `http://127.0.0.1:<port>/<token>/` of a
  server), the path of the page in the site. It starts with `/`, and is decoded for display
  (`forDisplay`).
* for any other page, its whole address as it is. -/
def shown (url : String) (bases : List String) : String :=
  match bases.find? fun b => !b.isEmpty && (url ++ "/").startsWith (withSlash b) with
  | some b =>
    let b := withSlash b
    if url.length < b.length then "/" else "/" ++ forDisplay (url.drop b.length).toString
  | none => url

end WebLocation

/-- Where the page of a web tab comes from: what its `lean:` and `ideil:` links can make IDEiL do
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

/-- True if `rest` (an address below the base of the documentation server) is a page of book `id`.
This is true when its path starts with `<id>/` and no part of the path is, or decodes to, `.` or
`..`. -/
def inBook (rest id : String) : Bool :=
  let path := ((rest.splitOn "#").headD "").splitOn "?" |>.headD ""
  let parts := path.splitOn "/"
  let dot (p : String) : Bool :=
    let d := (Ideil.Core.Url.percentDecode p).getD p
    d == "." || d == ".."
  !id.isEmpty && parts.length ≥ 2 && parts.headD "" == id && !parts.any dot

/-- Where page `url` comes from:

* on the base `docs?` of the documentation server, a book of `books`, or another own page of IDEiL.
  `books` are the bundled books that it serves, by their path below the base.
* on one of the bases `sites` of the other servers, a page of IDEiL's own sites;
* anything else, elsewhere. -/
def of (url : String) (docs? : Option String) (books : List String) (sites : List String) :
    WebSource :=
  match docs?.bind (under? url) with
  | some rest => if books.any (inBook rest) then .book else .ownSite
  | none => if sites.any fun b => (under? url b).isSome then .ownSite else .elsewhere

/-- True if a link of a page from `src` can act. These links can act:

* `lean:scratch/` (`scratch`, which puts code where the next Run runs it) only from a bundled book;
* `lean:decl`, `lean:source` and `ideil:source` (which open a file in the editor) from a book and
  from any other page of IDEiL's own sites (`ownSite`: the manual, and the sites of IDEiL's other
  servers);
* nothing from elsewhere. -/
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

/-- True if `url` is an http or https address. -/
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

/-- True if IDEiL can open `url` outside the page (the browser, the mail application): http, https
and mailto only. -/
def outsideOk (url : String) : Bool := isHttp url || schemeOf url == "mailto"

/-- What IDEiL does with address `url` that a page of tab `page` asked to open outside its own
navigation (a link elsewhere, a new window):

* on the page's own http(s) origin, it loads in the tab;
* another http, https or mailto address goes to the system;
* anything else is refused. -/
def verdict (url page : String) : WebSchemeVerdict :=
  match origin? url with
  | some o => if origin? page == some o then .inTab else .outside
  | none => if outsideOk url then .outside else .refuse

/-- True if a page of tab `page` can navigate itself to `url` (the native side reports it, and lets
it continue). These are permitted:

* http and https (another origin never gets here, because it is reported as a link elsewhere);
* `about:` (the empty and error pages);
* from a local file that the user opened, another local file.

Anything else (`data:`, `blob:`, the scheme of a local application, a file from a web page) is
refused. -/
def navOk (url page : String) : Bool :=
  isHttp url || schemeOf url == "about" || (schemeOf url == "file" && schemeOf page == "file")

end WebScheme

end Ideil.UI
