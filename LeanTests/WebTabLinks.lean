/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App
import Ideil.UI.PxTargets
import Ideil.Project.BlueprintAnchors
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import Ideil.UI.Panel

/-!
# Web tab links

Run from `LeanTests/Gui.lean`'s `main`:

1. the toolbar's `Lean` on a blueprint page jumps to the declaration(s) the page documents (the
   `data-lean-decls` anchors of the built page, `BlueprintAnchors.declsInPage`): the node the
   URL's fragment names, else the page's nodes (a pick when several); on a page without any it is
   dimmed with a tooltip and says so;
2. what a `lean:source/…` link may open (`BlueprintAnchors.resolveSource`,
   `docs/decisions/WP6-F2-web-links.md`): a `.lean` file inside the project root (or one of its
   top-level folders) or inside a package of `.lake/packages`, symbolic links resolved; never a
   `..` path, an absolute path or a file a link inside the project points to elsewhere. (That a
   page's script cannot follow a `lean:` link at all is the native side's:
   `tests/gui/f2_web_gesture.txt`.)
-/

namespace WebTabLinks

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check evs hasJob withRtTempDir)
open Ideil.Project.BlueprintAnchors (declsInPage)

/-- A page as the verso-blueprint fork writes it (the tags cut to what matters). -/
def page : String :=
  "<html><body><h1 id=\"top\">Rupert pairs</h1>" ++
  "<div class=\"bp_wrapper\" title=\"«def:rupert»\" id=\"n-rupert--statement\" \
        data-lean-decls=\"IsRupert\">…</div>" ++
  "<div class=\"bp_wrapper\" id=\"n-shadow--statement\" data-lean-decls=\"Cayley.shadow \
        Cayley.RupPair\">…</div>" ++
  "<div class=\"bp_wrapper\" id=\"n-shadow--statement\" data-lean-decls=\"Cayley.shadow \
        Cayley.extra\">proof</div>" ++
  "<div class=\"bp_wrapper\" id=\"n-sep\" data-lean-decls=\"«foo bar» \
        Cayley.not_rupPair_of_sep\">…</div>" ++
  "<li class=\"bp_external_decl_item\" data-lean-decl=\"IsRupert\" \
        data-lean-source=\"A/B.lean:3:0-4:1\">…</li></body></html>"

private def base : String := "http://127.0.0.1:9/"
private def dir : String := "/w/_out/site/html-multi"

private def state : State :=
  let s : State :=
      { docs := #[{ doc := { path := "/w/a.lean" }, buf := Buffer.ofString "a\n" }], cols :=
          140, rows := 40, isGui := true }
  let s := { s with tree := FileTree.ofRoot "/w" "/" }.initTheme {}
  { s with blueprint := { detected := true, outDir := dir, outExists := true },
           site := { dir, url? := some base } }

private def leanButtonChecks (check : Check) : IO Unit := do
  let ds := declsInPage page
  check "QA9-202 declsInPage: each node once, facets merged, Lean's «» names kept, order kept"
    (ds == #[("n-rupert--statement", #["IsRupert"]),
          ("n-shadow--statement", #["Cayley.shadow", "Cayley.RupPair", "Cayley.extra"]),
             ("n-sep", #["«foo bar»", "Cayley.not_rupPair_of_sep"])]) s!"{ds}"
  check
      "QA9-202 sitePage?: a page, a directory, a fragment and a query dropped, other sites and \
            `..` refused"
    (RunWebJump.sitePage? base "http://127.0.0.1:9/Rupert-pairs/#n-sep" ==
        some "Rupert-pairs/index.html" &&
     RunWebJump.sitePage? base "http://127.0.0.1:9/" == some "index.html" &&
     RunWebJump.sitePage? "http://127.0.0.1:9" "http://127.0.0.1:9/a/b.html?x=1" ==
     some "a/b.html" &&
     RunWebJump.sitePage? base "http://127.0.0.1:10/a.html" == none &&
     RunWebJump.sitePage? base "http://127.0.0.1:9/a/../../etc/x.html" == none &&
     RunWebJump.sitePage? base "http://127.0.0.1:9/%2E%2E/x.html" == none) ""
  -- a blueprint page loads: its declarations are asked for
  let (s1, _) := state.openWebTab (base ++ "Rupert-pairs/") "Blueprint"
  let id := (s1.curWeb?.map (·.id)).getD 0
  let url := base ++ "Rupert-pairs/"
  let (s2, c2) := evs s1 [.app (.webEvent "done" id url)]
  check "QA9-202 a loaded blueprint page asks for its declarations (pageDecls job)"
    (hasJob c2 (· == .pageDecls id ⟨dir⟩ "Rupert-pairs/index.html" url)) s!"{repr c2}"
  let (s3, _) := evs s2 [.app (.webDecls id url ds)]
  let w3 := s3.curWeb?.getD default
  check "QA9-202 the answer is kept; Lean is on" (!w3.leanOff && w3.leanTargets.size == 6)
      s!"{w3.leanTargets}"
  -- Lean without a fragment: the page's declarations in a pick
  let (s4, _) := s3.webLean w3
  let pick : Array (String × PickAction) := match s4.overlay with
    | some (.quickPick q) => q.symbols.map fun (i : PickItem) => (i.label, i.action)
    | _ => #[]
  check "QA9-202 Lean on a page of several nodes: a pick of their declarations, each a jump"
    (pick.size == 6 && pick[0]! == ("IsRupert", .leanDecl "/w" "IsRupert")) s!"{pick.map (·.1)}"
  -- the pick's row jumps
  let (s5, c5) := evs s4 [.key .enter]
  check "QA9-202 the pick's row asks for the declaration"
      (hasJob c5 (· == .findDecl "/w" "IsRupert") && s5.overlay.isNone) s!"{repr c5}"
  -- a node in the URL (Reveal in Blueprint, a graph link): that node's declarations
  let (s6, _) := evs s3 [.app (.webEvent "nav" id (url ++ "#n-rupert--statement"))]
  let w6 := s6.curWeb?.getD default
  let (_, c7) := s6.webLean w6
  check "QA9-202 a same-page fragment moves the tab's URL; Lean jumps to the node's one declaration"
    (w6.url == url ++ "#n-rupert--statement" && hasJob c7 (· == .findDecl "/w" "IsRupert"))
        s!"{w6.url} {repr c7}"
  let (s8, _) := evs s3 [.app (.webEvent "nav" id (url ++ "#n-shadow--statement"))]
  let (s9, _) := s8.webLean (s8.curWeb?.getD default)
  let n9 := match s9.overlay with | some (.quickPick q) => q.symbols.size | _ => 0
  check "QA9-202 a node of three declarations: a pick of those three" (n9 == 3) s!"{n9}"
  -- a page without declarations: dimmed, a tooltip, a message
  let (s10, _) := evs s3 [.app (.webEvent "done" id (base ++ "Dependency-Graph/"))]
  let (s11, _) := evs s10 [.app (.webDecls id (base ++ "Dependency-Graph/") #[])]
  let w11 := s11.curWeb?.getD default
  let (s12, c12) := s11.webLean w11
  check "QA9-202 a page with no declaration: Lean off, says so, no job"
    (w11.leanOff && s12.message == RunWebJump.noDeclMsg && !hasJob c12 (fun _ => true)) s12.message
  check "QA9-202 the dimmed Lean has its tooltip"
      (PxTargets.tooltipText "web:lean.off" == some "No Lean declaration on this page") ""
  -- a page off the served site: known at once to have none
  let (s13, c13) := evs s3 [.app (.webEvent "done" id "https://example.org/x")]
  check "QA9-202 a page off the site: no job, Lean off"
      ((s13.curWeb?.getD default).leanOff && !hasJob c13 (fun _ => true)) ""
  -- pressed before the answer: asked, and the answer acts
  let (s14, c14) := s2.webLean (s2.curWeb?.getD default)
  let (_, c15) := evs s14 [.app (.webDecls id url #[("n", #["Only.one"])])]
  check "QA9-202 Lean before the answer: asked, then the jump"
    (hasJob c14 (· matches .pageDecls ..) && hasJob c15 (· == .findDecl "/w" "Only.one"))
        s!"{repr c15}"
  -- a stale answer (the tab moved on) is dropped
  let (s16, _) := evs s10 [.app (.webDecls id url ds)]
  check "QA9-202 an answer for another page is dropped"
      ((s16.curWeb?.getD default).declsPage != url) ""
  -- the detached window's strip button sends the page's own URL
  let (_, c17) := evs s6 [.app (.webEvent "focus" id "page"),
      .app (.webEvent "jump" id (url ++ "#n-rupert--statement"))]
  check "QA9-202 the detached strip's Lean: the same jump"
      (hasJob c17 (· == .findDecl "/w" "IsRupert")) s!"{repr c17}"

/-- `ln -s target link` (the runtime has no symlink call; a test may spawn). -/
def symlink (target link : System.FilePath) : IO Unit := do
  discard <| IO.Process.output { cmd := "ln", args := #["-s", target.toString, link.toString] }

private def sourceBoundsChecks (check : Check) : IO Unit := withRtTempDir fun t => do
  let root := t / "proj"
  let out := t / "outside"
  let pkgSrc := t / "pkgsrc"
  for d in [root / "A", root / "Pkg" / "M", root / ".lake" / "packages" / "dep" / "D", out / "O",
      pkgSrc] do
    IO.FS.createDirAll d
  for f in [root / "A" / "B.lean", root / "Pkg" / "M" / "N.lean",
      root / ".lake" / "packages" / "dep" / "D" / "E.lean",
            out / "secret.lean", out / "O" / "F.lean", root / "A" / "notes.txt",
            pkgSrc / "P.lean"] do
    IO.FS.writeFile f "-- x\n"
  symlink out (root / "Out")  -- a link inside the project to a folder outside
  -- a package that is a link (a path dependency)
  symlink pkgSrc (root / ".lake" / "packages" / "linked")
  let r (rel : String) : IO (Option String) := do
    return (← Ideil.Project.BlueprintAnchors.resolveSource root rel).map fun p =>
      (p.toString.drop (root.toString.length + 1)).toString
  check "QA9-204 lean:source: a module path under the root, a top-level folder, a package"
    ((← r "A/B.lean") == some "A/B.lean" && (← r "M/N.lean") == some "Pkg/M/N.lean" &&
     (← r "D/E.lean") == some ".lake/packages/dep/D/E.lean") s!"{← r "M/N.lean"}"
  check "QA9-204 lean:source: `..` refused at any depth"
    ((← r "../outside/secret.lean") == none && (← r "A/../../outside/secret.lean") == none &&
        (← r "..") == none) ""
  check "QA9-204 lean:source: absolute paths and `~` refused (the file exists)"
    ((← r (out / "secret.lean").toString) == none && (← r "/etc/hosts") == none &&
        (← r "~/x.lean") == none) ""
  check "QA9-204 lean:source: a link inside the project to a folder outside is not followed"
    ((← r "Out/secret.lean") == none && (← r "O/F.lean") == none) s!"{← r "O/F.lean"}"
  check "QA9-204 lean:source: a package that is a link is a package (its own files only)"
    ((← r "P.lean") == some ".lake/packages/linked/P.lean" && (← r "secret.lean") == none)
        s!"{← r "P.lean"}"
  check "QA9-204 lean:source: only .lean files, no backslash or NUL"
    ((← r "A/notes.txt") == none && (← r "A\\B.lean") == none && (← r "A/B.lean\x00") == none) ""
  -- the link's own form: percent-encoding is decoded before the check
  check "QA9-204 lean:source: an encoded absolute path is still refused"
    ((RunWebJump.parse? "lean:source/%2Fetc%2Fhosts:1:0") == some (.source "/etc/hosts" 1 0) &&
     !Ideil.Project.BlueprintAnchors.sourceRelOk "/etc/hosts") ""

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  leanButtonChecks check
  sourceBoundsChecks check

end WebTabLinks
