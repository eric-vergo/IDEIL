/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import LeanTests.PixelHitPath

/-!
# The OUTLINE section at any height

The side bar's tree and its OUTLINE section are split by a sash in points, as VS Code's panes: a
drag moves the section's top with the pointer from where it was pressed, within both panes'
minimums; the section keeps its height while folded; a double click gives back the automatic
height; the session remembers it, and a session written without it loads the automatic height.
These checks drag the sash through the stub shell by its named target, as a user does, and read the
frame's targets, the layout and the session text.
-/

namespace LeanTests.OutlineSash

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- A GUI state on a `1280 × h` point window: the side bar shown, a Lean document with `n`
outline symbols. -/
def state (h n : Nat) : State :=
  let s := PixelChrome.guiDocs 1280 h #["/w/a.lean"]
  let syms : Array UISymbol := (List.range n).toArray.map fun i =>
    { name := s!"sym{i}", kind := "theorem", selection := (⟨i, 0⟩, ⟨i, 4⟩), depth := 0 }
  let s := s.modifyDoc fun d => { d with symbols := syms, symbolsGot := some d.editGen }
  { s with prefs := { s.prefs with sidebar := true } }

/-- Mouse events at the named target `t` (offset `dy` points): `k` press, drag or release. -/
def ev (k : MouseKind) (t : String) (clicks : Nat := 1) : Event :=
  .mouse { kind := k, button := .left, col := 0, row := 0, target := t, clicks }

/-- Run events through the stub shell (pixel chrome, `1280 × h` points), one frame each. -/
def drive (h : Nat) (st : State) (evs : List Event) : IO (Option State) := do
  let (r, b) ← PixelChrome.pxShell 1280 h
  let some sh ← IdeilGui.step b {} { st := st } | return none
  let mut sh := sh
  for e in evs do
    r.events.set #[e]
    let some sh' ← IdeilGui.step b {} sh | return none
    sh := sh'
  return some sh.st

/-- The y of the named target `t`. -/
def yOf (s : State) (t : String) : Option Nat := (PxTargets.find? s t).map (·.y)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let s0 := state 800 40
  let some sash := PxTargets.find? s0 "sash:outline"
    | check "outline sash: the sash is a named target" false ""; return
  let some top0 := yOf s0 "section:outline" | check "outline sash: section header" false ""; return
  check "outline sash: the sash is centred on the section header's top edge"
    (sash.y + 2 == top0 && sash.h == 4) s!"{repr sash} {top0}"
  -- drag the sash 97 points up (not a multiple of a row: any height)
  let some s1 ← drive 800 s0 [ev .press "sash:outline", ev .drag "sash:outline by 0 -97",
      ev .release "sash:outline by 0 -97"] | check "outline sash: shell" false ""; return
  let top1 := (yOf s1 "section:outline").getD 0
  check "outline sash: a drag moves the section's top with the pointer, to the point"
    (s1.prefs.outlinePt > 0 && top1 + 97 == top0) s!"{top0} → {top1}, {s1.prefs.outlinePt}"
  -- the tree's view ends at the section; the symbol rows start under its header
  let body := (yOf s1 "outline:sym0").getD 0
  check "outline sash: the first symbol row right under the header"
    (body == top1 + FileTree.headerPt) s!"{body} {top1}"
  -- a press on a symbol row after the drag jumps to that symbol (the hit map follows)
  let some s2 ← drive 800 s1 [ev .press "outline:sym1", ev .release "outline:sym1"]
    | check "outline sash: shell 2" false ""; return
  check "outline sash: a press on a symbol row after the drag jumps to it"
    (s2.buf.cur.line == 1) s!"{repr s2.buf.cur}"
  -- far down and far up: both panes keep their minimums
  let some sLow ← drive 800 s1 [ev .press "sash:outline", ev .drag "sash:outline by 0 2000",
      ev .release "sash:outline by 0 2000"] | check "outline sash: shell 3" false ""; return
  let some sHigh ← drive 800 s1 [ev .press "sash:outline", ev .drag "sash:outline by 0 -2000",
      ev .release "sash:outline by 0 -2000"] | check "outline sash: shell 4" false ""; return
  check "outline sash: the section keeps a header and a row, the tree a header and a row"
    (sLow.prefs.outlinePt == State.outlineMinPt &&
      (yOf sHigh "section:outline").any (· ≥ 32 + VsM.paneTitleH + State.treeMinPt))
    s!"{sLow.prefs.outlinePt} {yOf sHigh "section:outline"}"
  -- folded and expanded again: the same height
  let f1 := PixelHitPath.settle { s1 with outlineOpen := false }
  let f2 := PixelHitPath.settle { f1 with outlineOpen := true }
  check "outline sash: folding and expanding keeps the section's height"
    (f1.prefs.outlinePt == s1.prefs.outlinePt && yOf f2 "section:outline" == some top1 &&
      (PxTargets.find? f1 "sash:outline").isNone) s!"{yOf f2 "section:outline"}"
  -- a double click on the sash: the automatic height
  let some s3 ← drive 800 s1 [ev .press "sash:outline", ev .release "sash:outline",
      ev .press "sash:outline", ev .release "sash:outline"]
    | check "outline sash: shell 5" false ""; return
  check "outline sash: a double click gives back the automatic height"
    (s3.prefs.outlinePt == 0 && yOf s3 "section:outline" == some top0)
    s!"{yOf s3 "section:outline"}"
  -- the session
  let sess : Session := { root := "/w" }
  let withPt := s1.sessionPanes sess
  check "outline sash: the session writes outlinePt and reads it back"
    (withPt.outlinePt == some s1.prefs.outlinePt &&
      (withPt.toLines.contains s!"outlinePt = {s1.prefs.outlinePt}") &&
      ((Session.ofLines withPt.toLines).bind (·.outlinePt)) == some s1.prefs.outlinePt) ""
  let some old := Session.ofLines #["version = 1", "root = /w", "active = 0"]
    | check "outline sash: an old session reads" false ""; return
  check "outline sash: a session written without it loads the automatic height"
    (old.outlinePt.isNone && (s1.applySessionPrefs old).prefs.outlinePt == 0) ""

end LeanTests.OutlineSash
