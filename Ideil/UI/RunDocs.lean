import Ideil.UI.RunWebTab
import Ideil.UI.Completion
import Ideil.UI.DocsUrl

/-!
# Mathlib docs lookup (round 4 B4)

`Go: Open Documentation` (`Command.openDocs`; Ctrl-Shift-D / Cmd-Shift-D in the GUI, the
palette, the Go menu, the text context menu's `Open Documentation` over an identifier) shows the
hosted documentation page of the identifier at the cursor:

1. the command puts a `NavKind.docs` request into `State.navReq?` (as `RunNav.navRequest` does;
   this file sits below `RunNav` in the import graph, so the request is built here);
2. the bridge (`EngineBridge.startNav`, tag 9) answers `EngineUpdate.docs (id, loc?, name)`: the
   first definition location and the hover signature's full name (`DocsUrl.fullNameOfSignature`);
3. `RunNav.handleAnswer` hands the answer to `State.docsAnswer`: the module page of the
   definition's file (`DocsUrl.moduleOfPath`, or `moduleOfName?` when the source was not found)
   with the name as the anchor; the GUI opens it in B3's web window (`AppJob.webOpen url
   "Documentation"`), the terminal in the browser (`Cmd.openUrl`); a project-local definition
   (or one in a library the site does not host) gives `No hosted docs for <name> (project-local)`.

`State.docsBase` (`IDEIL_DOCS_BASE`, tests) replaces the site; `""` is `DocsUrl.docsBase`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunDocs

/-- The web window's title. -/
def title : String := "Documentation"

/-- No page for a definition that is not in a hosted library. -/
def noDocsMsg (name : String) : String := s!"No hosted docs for {name} (project-local)"

def noIdentMsg : String := "Nothing to look up at the cursor"

/-- The site in use. -/
def baseOf (s : State) : String := if s.docsBase.isEmpty then DocsUrl.docsBase else s.docsBase

/-- The identifier word at `p` (`""`: none). -/
def wordAt (s : State) (p : Pos) : String :=
  let (a, b) := s.buf.wordAt p
  let w := s.buf.textRange ⟨p.line, a⟩ ⟨p.line, b⟩
  if w.isEmpty || !w.all Completion.isIdChar || (w.toList.headD '0').isDigit then "" else w

/-- The documentation URL of `name` defined at `loc` (`none`: not hosted). -/
def urlFor (s : State) (loc : UILocation) (name : String) : Option String :=
  let m? := if loc.path.toString.isEmpty then loc.module?.bind DocsUrl.moduleOfName?
    else DocsUrl.moduleOfPath s.tree.root.toString loc.path.toString
  m?.map (DocsUrl.urlOf (baseOf s) · name)

/-- The command: ask the engine about the identifier at the cursor. -/
def openDocs (s : State) : State × Array Cmd :=
  if s.engineLabel.startsWith "external" then
    ({ s with message := "Not available with the external engine" }, #[])
  else if s.readOnly then ({ s with message := "No engine for this file (read-only)" }, #[])
  else if (wordAt s s.buf.cur).isEmpty then ({ s with message := noIdentMsg }, #[])
  else
    ({ s with navReq? := some { id := s.navNextId, kind := .docs, pos := s.buf.cur, path := s.doc.path },
              navNextId := s.navNextId + 1 }, #[])

def handle : Command → State → Option (State × Array Cmd)
  | .openDocs, s => some (openDocs s)
  | _, _ => none

end RunDocs

namespace State

/-- The engine's answer (`NavAnswer.docs`, already checked to be the latest request's): open the
page in the web window (GUI) or the browser (terminal), or say why not. -/
def docsAnswer (s : State) (loc? : Option UILocation) (name : String) : State × Array Cmd :=
  let name := if name.isEmpty then
      RunDocs.wordAt s ((s.navReq?.map (·.pos)).getD s.buf.cur) else name
  match loc? with
  | none => ({ s with message := s!"No definition found for {if name.isEmpty then "the identifier" else name}" }, #[])
  | some loc =>
    match RunDocs.urlFor s loc name with
    | some url =>
      if s.isGui then  -- round 5 B8: a web tab (the documentation tab reused)
        let base := RunDocs.baseOf s
        let (s, c) := s.openWebTab url RunDocs.title (reuse := (·.url.startsWith base))
        ({ s with message := s!"Documentation: {name}" }, c)
      else ({ s with message := s!"Opening {url}" }, #[.openUrl url])
    | none => ({ s with message := RunDocs.noDocsMsg name }, #[])

end State

end Ideil.UI
