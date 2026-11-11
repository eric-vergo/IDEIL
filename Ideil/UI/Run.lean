import Ideil.UI.RunCore
import Ideil.UI.RunPanel
import Ideil.Edit.Run
import Ideil.UI.RunInfoview
import Ideil.UI.RunTree
import Ideil.UI.RunNav
import Ideil.UI.RunMenu
import Ideil.UI.RunTheme
import Ideil.UI.RunTerminal
import Ideil.UI.RunBounds
import Ideil.UI.RunSearch
import Ideil.UI.RunGit
import Ideil.UI.RunDiff
import Ideil.UI.ThemeEditor
import Ideil.UI.RunChrome
import Ideil.UI.RunDisk
import Ideil.UI.RunWorkspace
import Ideil.UI.RunImage
import Ideil.UI.RunLang
import Ideil.UI.RunMru
import Ideil.UI.RunMarkdown
import Ideil.UI.RunSplit
import Ideil.UI.RunWeb
import Ideil.UI.RunBlueprint
import Ideil.UI.RunWebJump  -- round 5 B8
import Ideil.UI.RunBlueprintFresh  -- round 5 B9
import Ideil.UI.RunDocs  -- B4
import Ideil.UI.RunScratch  -- B6
import Ideil.UI.RunDialog  -- M1
import Ideil.UI.RunMouse  -- M2
import Ideil.UI.RunSorries  -- B5
import Ideil.UI.RunHelp  -- D1

/-!
# `Command.run` (WP2-P1)

`Command.run c s` asks each handler of `Command.handlers` in turn; the first that returns
`some` wins, and a command nobody implements says "Not available yet: <title>".

How a later package adds its commands, without touching `Commands.lean` or `RunCore.lean`:
write `Ideil/<Area>/Run.lean` with `def handle : Command → State → Option (State × Array Cmd)`
(matching only its own constructors, `| _ => none` for the rest), import it here, and add it to
`handlers` (one line). Handlers earlier in the list take precedence, so a package that
replaces a core behaviour (P4's `nextDiag`) goes before `RunCore.handle`.
-/

namespace Ideil.UI

/-- A command handler: `none` when it does not implement the command. -/
abbrev CommandHandler := Command → State → Option (State × Array Cmd)

namespace Command

/-- The handlers, highest precedence first. Later packages add theirs here. -/
def handlers : List CommandHandler := [
  RunPanel.handle,  -- P4: find, panel tabs, nextDiag/prevDiag (before core), back/forward
  Ideil.Edit.Run.handle,  -- P2b: editing ops, toggleAbbrev
  RunInfoview.handle,  -- P5: pin, toggle (auto-show off), infoview width when focused
  RunGit.handle,  -- WP3-U6: git commands; F5 refreshes git too (before RunTree)
  RunTree.handle,  -- P6: quick open files, sidebar commands, F6 reveal (before core)
  RunNav.handle,  -- P7: definition, hover, references, rename, outline (before core), completion
  RunMenu.handle,  -- WP3-U2: Shift-F10, Close Other Tabs, Copy Path
  ThemeEditor.handle,  -- WP3-U10b: the theme editor tab (its Save before U10a's)
  RunTheme.handle,  -- WP3-U10a: Color Theme…, Save Theme, presets
  RunTerminal.handle,  -- WP3-T3: toggle / kill the terminal panel's shell
  RunSearch.handle,  -- WP3-U5: find / replace in files
  RunDiff.handle,  -- WP3-U7: diff with HEAD / another file, Comparator audit
  RunCodeActions.handle,  -- E3: Quick Fix… (Alt-Enter; GUI Ctrl-. / Cmd-.)
  RunDisk.handle,  -- F (QA6-502): File: Revert File
  RunWorkspace.handle,  -- WP4-W1: Open Folder / File / Recent, Welcome, Close Folder
  RunImage.handle,  -- round 4 C3: image tab zoom (before core's zoom)
  RunLang.handle,  -- round 4 C1: Change Language Mode
  RunMru.handle,  -- round 4 W3: Palette: Clear Recently Used
  RunMarkdown.handle,  -- round 4 C2: Markdown: Open Preview (to the Side)
  RunSplit.handle,  -- round 4 C4: split editor
  RunWeb.handle,  -- round 4 B3: Open URL in Web View, Close Web View
  RunWebTab.handle, RunWebJump.handle,  -- round 5 B8: web tabs; Blueprint: Open (web tab), Reveal
  RunBlueprintFresh.handle,  -- round 5 B9: Blueprint: Rebuild (force), Toggle Rebuild on Save
  RunBlueprint.handle,  -- round 4 B1: Blueprint: Build / Build and Serve / Stop / Open…, Build: Cancel
  RunDocs.handle,  -- round 4 B4: Go: Open Documentation
  RunScratch.handle,  -- round 4 B6: Lean: Scratchpad, the panel's Run / Clear / History
  RunTreeOps.handle, RunM2.handle,  -- round 4 M2: Explorer: New File… / New Folder… / Rename… / Delete…, Terminal: New Shell, Search: Run Last Search Again
  RunSorries.handle,  -- round 4 B5: Lean: Sorry Tracker
  RunHelp.handle,  -- D1: Help: Documentation, About IDEiL
  RunCore.handle]

/-- Run command `c`. -/
def run (c : Command) (s : State) : State × Array Cmd :=
  match handlers.findSome? (· c s) with
  | some (s, cs) =>
    -- F (QA6-502): F5, a diff or an audit first re-reads the tabs whose file changed on disk
    if RunDisk.wantsCheck c then (s, #[Cmd.checkDisk true] ++ cs) else
    -- F (QA6-515): an undo / redo (e.g. of a Replace in Files) while the Search tab shows its
    -- hits searches again, so the list never shows lines that are gone
    if (c == .undo || c == .redo) && cs.contains .docChanged && s.panel.tab == .search &&
        s.build.visible && !s.search.query.isEmpty && s.search.running.isNone &&
        s.search.pendingReplace.isNone then
      let (s', cs') := s.startSearch s.search.query
      (s', cs ++ cs')
    else (s, cs)
  | none => ({ s with message := c.notAvailable }, #[])

/-- Whether some handler implements `c` in state `s` (the palette could dim the others). -/
def available (c : Command) (s : State) : Bool := (handlers.findSome? (· c s)).isSome

end Command

end Ideil.UI
