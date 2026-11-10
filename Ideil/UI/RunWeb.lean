import Ideil.UI.RunWebTab

/-!
# Open URL in Web View (round 4 B3; round 5 B8: a web tab)

Round 4 had a separate native web window (`c/ideil_gui_web.m`); round 5 B8 retired it: every page
opens in a web tab of the main window (`Ideil/UI/RunWebTab.lean`), which can be moved into its own
window and docked back.

* `openUrlInWebView` ("View: Open URL in Web View…"): an input prompt for a URL (prefilled
  `https://`, or `IDEIL_WEB_TEST_URL` in tests) with a clickable `Open in Web View` row; the URL
  (`normalize`: a path becomes `file://`, a bare host gets `https://`) opens in a new web tab
  (`State.openWebTab`; the terminal opens the browser).
* `closeWebView` ("View: Close Web View"): closes the active web tab.
* `AppMsg.webEvent kind 0 arg` (`webMsg`, id 0: not a tab): `unsupported` (the terminal had no
  viewer: the browser opens), `jump` (B2's reader hook, `jumpHook`).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunWeb

/-- The prompt's title. -/
def prompt : String := "URL to open in the web view (Enter or the row opens it, Esc cancels)"

/-- What the shells answer when there is no web window. -/
def unsupportedMsg : String := "No window server for the viewer; opening in the browser"
/-- F-12 (QA8-105): the viewer turned off by the environment. -/
def viewerOffMsg : String := "Viewer disabled (IDEIL_VIEWER=off); opening in the browser"

/-- A typed URL as WebKit takes it: a path becomes `file://`, a bare host gets `https://`;
`none` when nothing was typed. -/
def normalize (u : String) : Option String :=
  let u := u.trimAscii.toString
  if u.isEmpty || u == "https://" || u == "http://" then none
  else if u.startsWith "/" then some ("file://" ++ u)
  else if (u.splitOn "://").length > 1 || u.startsWith "about:" || u.startsWith "lean:" || u.startsWith "ideil:" then some u
  else some ("https://" ++ u)

/-- A URL the editor handles itself (a `lean:` / `ideil:` link). -/
def isLeanUrl (u : String) : Bool :=
  let l := u.toLower
  l.startsWith "lean:" || l.startsWith "ideil:"

/-- `x y w h` (the frame of a `closed` event). -/
def parseFrame? (t : String) : Option (Nat × Nat × Nat × Nat) :=
  match (t.splitOn " ").filter (!·.isEmpty) |>.map String.toNat? with
  | [some x, some y, some w, some h] => if w > 0 && h > 0 then some (x, y, w, h) else none
  | _ => none

/-- B2 (blueprint reader) hook: a `jump` URL (the `Lean` button's page, an anchor, a `lean:` link)
becomes a jump to the Lean declaration; `none`: not handled (the message names the URL). -/
def jumpHook (_s : State) (_url : String) : Option (State × Array Cmd) := none

/-- Open URL in Web View: the prompt, then (its accept: `pickAccepted?`) the window. -/
def openPrompt (s : State) : State × Array Cmd :=
  match s.pickAccepted? with
  | some typed =>
    let s := { s with pickAccepted? := none }
    match normalize typed with
    | some url => s.openWebTab url "Web View"  -- round 5 B8: a web tab (was the round-4 window)
    | none => ({ s with message := "No URL to open" }, #[])
  | none =>
    let q0 := if s.web.testUrl.isEmpty then "https://" else s.web.testUrl
    let s := s.openQuickPick (.input prompt fun _ => some .openUrlInWebView) (query := q0)
    match s.overlay with
    | some (.quickPick q) =>
      ({ s with overlay := some (.quickPick { q with selectAll := false, inputRow? := some "Open in Web View" }.refresh) }, #[])
    | _ => (s, #[])

def handle : Command → State → Option (State × Array Cmd)
  | .openUrlInWebView, s => some (openPrompt s)
  | .closeWebView, s =>  -- round 5 B8: the active web tab
    some (if s.cur.kind.isWeb then s.closeTab s.active else ({ s with message := "The active tab is not a web page" }, #[]))
  | _, _ => none

end RunWeb

namespace State

/-- `AppMsg.webEvent kind 0 url` (see the module doc). -/
def webMsg (s : State) (kind url : String) : State × Array Cmd :=
  match kind with
  | "jump" => (RunWeb.jumpHook s url).getD ({ s with message := s!"Jump to Lean: {url}" }, #[])
  | "unsupported" => ({ s with message := RunWeb.unsupportedMsg }, #[.openUrl url])
  | _ => (s, #[])

end State

end Ideil.UI
