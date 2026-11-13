/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State

/-!
# Asking for the lexer's catch-up and adopting it

The reducer's side of `Ideil.UI.LexAhead`. After a frame that showed lines from a guess
(`HighlightCache.wants`), the shell asks for the catch-up of that tab (`kick`, called by the
shared loop right after `prepareFrame`): one task per tab at a time. Its answer
(`AppMsg.lexAhead`) is adopted when it is for the tab's text (`answer`); when edits came in
meanwhile and the tab still shows guessed lines, it is the seed of the next task, through the
change the version log holds since then (`LexAhead.rebase`).
-/

namespace Ideil.UI

open Ideil.Core

namespace RunLexAhead

/-- A catch-up not answered after this many milliseconds is given up (the tab was saved under
another name, or the answer was lost), so a new one may start. -/
def lostMs : Nat := 30000

/-- The catch-up job of `d` (the tab of `path`) at clock `now`, when its last frame showed guessed
lines and no task is computing one: the tab marked as waiting, and the job. -/
def kickDoc (now : Nat) (d : EditorDoc) : EditorDoc × Option AppJob :=
  if !(d.kind matches .text) || !d.hl.wants then (d, none) else
  if d.lexAhead?.any fun (_, t) => now < t + lostMs then (d, none) else
  let seed : LexAhead.Seed :=
    { hl := d.hl, math := d.math, kind := d.math.kind, lines := d.buf.lines, gen := d.hl.gen }
  ({ d with lexAhead? := some (d.hl.gen, now) }, some (.lexAhead d.doc.path seed))

/-- The catch-up jobs the last frame wants: for the active tab of each editor group
(`prepareFrame` brings only those up to date). -/
def kick (s : State) : State × Array AppJob :=
  let (d, j₁) := kickDoc s.nowMs s.cur
  let s := s.modifyDoc fun _ => d
  if !s.isSplit then (s, j₁.toArray) else
  let o := s.swapped
  let (d₂, j₂) := kickDoc s.nowMs o.cur
  ((o.modifyDoc fun _ => d₂).swapped, j₁.toArray ++ j₂.toArray)

/-- What answer `a` does to the tab `d`: adopted when the tab is still at its version (the guessed
window goes, the math cache is the answer's when the preview's kind is the same); when the tab
moved on and still shows guessed lines, the next task from the answer (`LexAhead.rebase`); else
dropped (the next frame asks again from the tab's own caches if it needs to). -/
def answerDoc (now : Nat) (a : LexAhead.Answer) (d : EditorDoc) : EditorDoc × Option AppJob :=
  let d := { d with lexAhead? := none }
  if d.hl.lang != a.hl.lang then (d, none) else
  if d.hl.gen == a.gen then
    let math := if a.math.kind == d.math.kind && a.math.kind != .none then a.math else d.math
    ({ d with hl := d.hl.adopt a.hl, math := { math with provSpans := #[], provStarts := #[] } },
      none)
  else if !d.hl.wants then (d, none) else
  match LexAhead.rebase a d.hl d.math.kind with
  | some seed => ({ d with lexAhead? := some (d.hl.gen, now) }, some (.lexAhead d.doc.path seed))
  | none => (d, none)

/-- The catch-up answer `a` for the tab of `path` arrived (`AppMsg.lexAhead`): applied to that tab
when it waits for this version (`answerDoc`); an answer nobody waits for is dropped. -/
def answer (s : State) (path : System.FilePath) (a : LexAhead.Answer) : State × Array Cmd :=
  let waits (d : EditorDoc) := d.doc.path == path && (d.lexAhead?.map (·.1)) == some a.gen
  let step (docs : Array EditorDoc) : Array EditorDoc × Array Cmd :=
    docs.foldl (init := (#[], #[])) fun (out, cs) d =>
      if !waits d then (out.push d, cs) else
      let (d, j?) := answerDoc s.nowMs a d
      (out.push d, cs ++ (j?.map Cmd.io).toArray)
  let (docs, c₁) := step s.docs
  match s.other? with
  | none => ({ s with docs }, c₁)
  | some g =>
    let (gd, c₂) := step g.docs
    ({ s with docs, other? := some { g with docs := gd } }, c₁ ++ c₂)

end RunLexAhead

end Ideil.UI
