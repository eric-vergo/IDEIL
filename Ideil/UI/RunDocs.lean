/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunWebTab
import Ideil.UI.Completion
import Ideil.UI.DocsUrl
import Ideil.Core.Ident
import Ideil.UI.FileTree

/-!
# Find the Mathlib docs

`Go: Open Documentation` (`Command.openDocs`) shows the hosted documentation page of the identifier
at the cursor. Ctrl-Shift-D runs it, or Cmd-Shift-D in the GUI. The palette, the Go menu, and `Open
Documentation` of the text context menu over an identifier also run it. Then these steps occur:

1. The command puts a `NavKind.docs` request into `State.navReq?`, as `RunNav.navRequest` does. This
   file is below `RunNav` in the import graph, so it builds the request here.
2. The bridge (`EngineBridge.startNav`, tag 9) answers `EngineUpdate.docs (id, loc?, name)`. This is
   the first definition location, and the full name of the hover signature
   (`DocsUrl.fullNameOfSignature`).
3. `RunNav.handleAnswer` gives the answer to `State.docsAnswer`. This finds the module page of the
   file of the definition, with the name as the anchor. It uses `DocsUrl.moduleOfPath`, or
   `moduleOfName?` when the source was not found.
4. The GUI opens the page in a web tab (it uses the documentation tab again). The terminal opens it
   in the browser (`Cmd.openUrl`).
5. A definition local to the project (or in a library that the site does not host) gives
   `No hosted docs for <name> (project-local)`.

`State.docsBase` (`IDEIL_DOCS_BASE`, for tests) replaces the site. `""` means `DocsUrl.docsBase`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunDocs

/-- The title of the documentation web tab. -/
def title : String := "Documentation"

/-- The message when there is no page for a definition that is not in a hosted library. -/
def noDocsMsg (name : String) : String := s!"No hosted docs for {name} (project-local)"

/-- The status message when there is no identifier at the cursor. -/
def noIdentMsg : String := "Nothing to look up at the cursor"

/-- The site in use. -/
def baseOf (s : State) : String := if s.docsBase.isEmpty then DocsUrl.docsBase else s.docsBase

/-- The identifier word at `p` (`""`: none). -/
def wordAt (s : State) (p : Pos) : String :=
  match s.buf.identWordAt? p with
  | some (a, b) => s.buf.textRange ⟨p.line, a⟩ ⟨p.line, b⟩
  | none => ""

/-- The documentation URL of `name` defined at `loc` (`none`: not hosted). Without the source, the
folder of the module's build product decides (`DocsUrl.moduleOfBuildProduct?`), else its name. -/
def urlFor (s : State) (loc : UILocation) (name : String) : Option String :=
  let m? := if !loc.path.toString.isEmpty then
      DocsUrl.moduleOfPath s.tree.root.toString loc.path.toString
    else if !loc.buildProduct.isEmpty then
      DocsUrl.moduleOfBuildProduct? s.tree.root.toString loc.buildProduct
    else loc.module?.bind DocsUrl.moduleOfName?
  m?.map (DocsUrl.urlOf (baseOf s) · name)

/-- Go: Open Documentation. This asks the engine about the identifier at the cursor (a
`NavKind.docs` request in `navReq?`). IDEiL refuses it on a read-only tab and outside an identifier.
-/
def openDocs (s : State) : State × Array Cmd :=
  if s.readOnly then s.say "No engine for this file (read-only)"
  else if (wordAt s s.buf.cur).isEmpty then s.say noIdentMsg
  else
    ({ s with navReq? := some
                { id := s.navNextId, kind := .docs, pos := s.buf.cur, path := s.doc.path },
              navNextId := s.navNextId + 1 }, #[])

/-- Go: Open Documentation, or `none` for the other commands. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c, s with
  | .openDocs, s => some (openDocs s)
  | _, _ => none

end RunDocs

namespace State

/-- The answer of the engine (`NavAnswer.docs`, which IDEiL already found to be the answer of the
latest request). This opens the page in a web tab (GUI) or the browser (terminal), or tells why not.
-/
def docsAnswer (s : State) (loc? : Option UILocation) (name : String) : State × Array Cmd :=
  let name := if name.isEmpty then
      RunDocs.wordAt s ((s.navReq?.map (·.pos)).getD s.buf.cur) else name
  match loc? with
  | none => s.say s!"No definition found for {if name.isEmpty then "the identifier" else name}"
  | some loc =>
    match RunDocs.urlFor s loc name with
    | some url =>
      if s.isGui then  -- a web tab, the documentation tab reused
        let base := RunDocs.baseOf s
        let (s, c) := s.openWebTab url RunDocs.title (reuse := (·.url.startsWith base))
        (s.withMessage s!"Documentation: {name}", c)
      else (s.withMessage s!"Opening {url}", #[.openUrl url])
    | none => s.say (RunDocs.noDocsMsg name)

end State

end Ideil.UI
