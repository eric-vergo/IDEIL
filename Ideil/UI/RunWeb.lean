/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunWebTab

/-!
# Open URL in Web View

Each page opens in a web tab of the main window (`Ideil/UI/RunWebTab.lean`). The user can move the
tab into its own window and dock it back.

* `openUrlInWebView` ("View: Open URL in Web View…"): an input prompt for a URL, with a clickable
  `Open in Web View` row. The prompt is prefilled with `https://`, or `IDEIL_WEB_TEST_URL` in tests.
  The URL (`normalize`: a path becomes `file://`, and a bare host gets `https://`) opens in a new
  web tab (`State.openWebTab`). The terminal opens the browser.
* `closeWebView` ("View: Close Web View"): closes the active web tab.
* `AppMsg.webEvent "unsupported" 0 url` (`webMsg`, id 0 is not a tab): the terminal had no viewer,
  so the browser opens. A `jump` event goes to the handler of the web tab, for any id
  (`State.webTabEvent`, `Ideil/UI/RunWebJump.lean`).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunWeb

/-- The title of the prompt. -/
def prompt : String := "URL to open in the web view (Enter or the row opens it, Esc cancels)"

/-- The status message when the terminal has no viewer: the page opens in the browser. -/
def unsupportedMsg : String := "No window server for the viewer; opening in the browser"
/-- The status message when `IDEIL_VIEWER=off` turns the viewer off: the page opens in the
browser. -/
def viewerOffMsg : String := "Viewer disabled (IDEIL_VIEWER=off); opening in the browser"

/-- A typed URL as WebKit takes it: a path becomes `file://`, and a bare host gets `https://`. The
value is `none` when nothing was typed. -/
def normalize (u : String) : Option String :=
  let u := u.trimAscii.toString
  if u.isEmpty || u == "https://" || u == "http://" then none
  else if u.startsWith "/" then some ("file://" ++ u)
  else if (u.splitOn "://").length > 1 || u.startsWith "about:" || u.startsWith "lean:" ||
    u.startsWith "ideil:" then some u
  else some ("https://" ++ u)

/-- Open URL in Web View: the URL prompt, then the web tab (on its accept, `pickAccepted?`). -/
def openPrompt (s : State) : State × Array Cmd :=
  match s.pickAccepted? with
  | some typed =>
    let s := { s with pickAccepted? := none }
    match normalize typed with
    | some url => s.openWebTab url "Web View"
    | none => s.say "No URL to open"
  | none =>
    let q0 := if s.web.testUrl.isEmpty then "https://" else s.web.testUrl
    let s := s.openQuickPick (.input prompt fun _ => some .openUrlInWebView) (query := q0)
    match s.overlay with
    | some (.quickPick q) =>
      ({ s with overlay := some
                  (.quickPick
                    { q with selectAll := false, inputRow? := some "Open in Web View" }.refresh) },
                    #[])
    | _ => (s, #[])

/-- Open URL in Web View and Close Web View, or `none` for the other commands. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c, s with
  | .openUrlInWebView, s => some (openPrompt s)
  | .closeWebView, s =>  -- the active web tab
    some
      (if s.cur.kind.isWeb then s.closeTab s.active else s.say "The active tab is not a web page")
  | _, _ => none

end RunWeb

namespace State

/-- `AppMsg.webEvent kind 0 url` (see the module doc). -/
def webMsg (s : State) (kind url : String) : State × Array Cmd :=
  match kind with
  | "unsupported" => (s.withMessage RunWeb.unsupportedMsg, #[.openUrl url])
  | _ => (s, #[])

end State

end Ideil.UI
