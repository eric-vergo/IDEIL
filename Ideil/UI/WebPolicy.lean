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

/-- A character a decoded location never shows: a control character (C0, DEL, C1), a line or
paragraph separator, the soft hyphen U+00AD, or a character the editor marks
(`Ideil.Core.Invisible.isFlagged`): one that changes the text's direction (the Arabic letter mark,
the left-to-right and right-to-left marks, the embeddings, overrides and isolates) or an
invisible formatting character (the zero-width space, non-joiner and joiner, the word joiner and
the invisible mathematical operators U+2060 to U+2064, the byte-order mark U+FEFF). -/
def unsafeChar (c : Char) : Bool :=
  let n := c.toNat
  n < 0x20 || (0x7F ≤ n && n ≤ 0x9F) || n == 0xAD || n == 0x2028 || n == 0x2029 ||
    Ideil.Core.Invisible.isFlagged c

/-- A byte whose escape stays as it is in a decoded location: `/`, `?`, `#` and `%` would make the
text name another page (as browsers' address bars keep them). -/
def keptByte (b : Nat) : Bool := b == 0x2F || b == 0x3F || b == 0x23 || b == 0x25

/-- `part` (a path or a fragment) percent-decoded for display, the escapes of `keptByte` left as
they are; `none` when an escape is malformed, the bytes are not UTF-8, or the text would show an
`unsafeChar`. -/
def decodePart (part : String) : Option String := Id.run do
  let cs := part.toList.toArray
  -- runs to decode, and the kept escapes between them
  let mut chunks : Array (Bool × String) := #[]
  let mut run := ""
  let mut i := 0
  while i < cs.size do
    let c := cs[i]!
    let kept? : Option String := if c != '%' then none else
      match cs[i+1]?.bind Ideil.Core.Hex.hexVal?, cs[i+2]?.bind Ideil.Core.Hex.hexVal? with
      | some a, some b =>
        if keptByte (a * 16 + b) then some (String.ofList (cs.extract i (i + 3)).toList) else none
      | _, _ => none
    match kept? with
    | some k => chunks := (chunks.push (false, run)).push (true, k); run := ""; i := i + 3
    | none => run := run.push c; i := i + 1
  chunks := chunks.push (false, run)
  let mut out := ""
  for (kept, t) in chunks do
    if kept then out := out ++ t else
    match Ideil.Core.Url.percentDecode t with
    | some d => if d.any unsafeChar then return none else out := out ++ d
    | none => return none
  return some out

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

end Ideil.UI
