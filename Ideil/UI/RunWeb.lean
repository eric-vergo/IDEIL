import Ideil.UI.RunWebTab

/-!
# The web window (round 4 B3)

The GUI has a native web window (`c/ideil_gui_web.m`: an `NSWindow` with `◀ ▶ ⟳ Lean` buttons
over a `WKWebView`) beside the editor window. The reducer only asks for it and hears back:

* `Cmd.io (.webOpen url title)` shows it (reused when open; the first one opens at
  `State.web.frame?`, else beside the main window), `.webLoad url` loads another page,
  `.webClose` orders it out. In the terminal (`Platform.web = none`) the shell answers
  `webEvent "unsupported" url` and `webMsg` opens the URL in the browser (`Cmd.openUrl`).
* `AppMsg.webEvent kind url` (`webMsg`): `opened` / `closed <x y w h>` keep `State.web.isOpen` and
  the frame (saved to the UI config's `webFrame` by `configKick`); `nav` / `done` the URL;
  `fail` a message; `jump` (the window's `Lean` button, or a `lean:` / `ideil:` link) goes to
  `jumpHook`, which B2 (the blueprint reader) fills in; without it a message names the URL.
* Commands: `openUrlInWebView` ("View: Open URL in Web View…") is the generic entry point: an
  input prompt for a URL (prefilled `https://`, or `IDEIL_WEB_TEST_URL` in tests) with a clickable
  `Open in Web View` row; `closeWebView`. Other packages (B1's served blueprint, B4's
  documentation) send `.io (.webOpen url title)` themselves.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunWeb

/-- The prompt's title. -/
def prompt : String := "URL to open in the web view (Enter or the row opens it, Esc cancels)"

/-- What the shells answer when there is no web window. -/
def unsupportedMsg : String := "Web view is GUI only; opening in the browser"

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
  | .closeWebView, s =>
    some (if s.web.isOpen then (s, #[.io .webClose]) else ({ s with message := "No web view is open" }, #[]))
  | _, _ => none

end RunWeb

namespace State

/-- `AppMsg.webEvent kind url` (see the module doc). -/
def webMsg (s : State) (kind url : String) : State × Array Cmd :=
  let jump (s : State) : State × Array Cmd :=
    (RunWeb.jumpHook s url).getD ({ s with message := s!"Jump to Lean: {url}" }, #[])
  match kind with
  | "opened" => ({ s with web := { s.web with isOpen := true, url } }, #[])
  | "closed" =>
    ({ s with web := { s.web with isOpen := false, frame? := (RunWeb.parseFrame? url).orElse fun _ => s.web.frame? } }, #[])
  | "nav" | "done" => if RunWeb.isLeanUrl url then jump s else ({ s with web := { s.web with url } }, #[])
  | "jump" => jump s
  | "fail" => ({ s with message := s!"Web view: could not load {url}" }, #[])
  | "unsupported" => ({ s with message := RunWeb.unsupportedMsg }, #[.openUrl url])
  | _ => (s, #[])

end State

end Ideil.UI
