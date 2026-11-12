/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Groups

/-!
# Problems rows and the outline's empty text

Lists derived from the open documents for the panel and the side bar: the Problems tab's rows
(`problems`: every open document's diagnostics, then the build entries about files that are not
open; `problemLabel`) and `outlineEmptyText`, what the OUTLINE section says when the active tab
has no symbols.
-/

namespace Ideil.UI

open Ideil.Core

namespace State

-- P4 begin: the Problems tab's rows

/-- F1b (QA5-03): a document's name in the Problems tab: relative to the workspace root when
it is inside it, else the file name of an absolute path. -/
def problemLabel (s : State) (p : System.FilePath) : String :=
  let root := s.tree.root
  let abs := Path.absOf p s.tree.cwd
  if !root.toString.isEmpty && Path.isStrictlyUnder abs root then Path.relToOr abs root
  else if p.toString.startsWith "/" then p.fileName.getD p.toString else p.toString

/-- Problems: every open document's diagnostics (tab order, by position), then the build
entries about files that are not open. -/
def problems (s : State) : Array Problem := Id.run do
  let mut out : Array Problem := #[]
  for d in s.allDocs do  -- round 4 C4: both groups
    let ds := d.diagnostics.qsort fun a b => decide (a.start < b.start)
    let label := s.problemLabel d.doc.path  -- F1b (QA5-03)
    for x in ds do
      out := out.push { severity := x.severity, path := d.doc.path, label,

                        pos := x.start, message := x.message }
  for e in s.build.data.entries do
    let isOpen := if e.file.isEmpty then e.inOpenFile
      else s.allDocs.any (·.doc.path.toString == e.file)
    if isOpen then continue
    let file := (e.label.splitOn ":").headD e.label
    let line := s.build.data.lines.getD e.outLine ""
    -- `error: file:6:8: message` → `message`
    let msg := match line.splitOn (e.label ++ ": ") with
      | _ :: rest@(_ :: _) => (e.label ++ ": ").intercalate rest
      | _ => line
    out := out.push { severity := if e.isError then .error else .warning, path := e.file,
                      label := file, pos := ⟨e.line - 1, e.col⟩, message := msg }
  return out

-- P4 end

-- F12 begin
/-- Round 5 F-12 (QA8-102): what the sidebar's OUTLINE says when the tab has no symbols: nothing
on a tab that is not text (web page, Welcome, theme editor, diff, image: no outline to have);
`(symbols unavailable)` only before a text tab's first outline (no engine request); otherwise
`(no symbols)` / `(no symbols yet)`. -/
def outlineEmptyText (s : State) : Option String :=
  if !(s.cur.kind matches .text) then none else
  let noEngine := s.readOnly || s.engineLabel.startsWith "engine: off"
  let computed := s.cur.symbolsGot.isSome || s.cur.symbolsSynAt.isSome
  some (if noEngine && !computed then "   (symbols unavailable)"
    else if !s.cur.lang.hasEngine || noEngine then "   (no symbols)"  -- round 4 C1: computed, none found
    else "   (no symbols yet)")
-- F12 end

end State

end Ideil.UI
