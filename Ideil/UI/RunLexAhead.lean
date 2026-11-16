/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.State.Doc
import Ideil.UI.State.Access
import Ideil.UI.State.Cmd
import Ideil.UI.State.Groups
import Ideil.UI.State.Record

/-!
# Asking for the lexer's catch-up and adopting it

The reducer's side of `Ideil.UI.LexAhead`. After a frame that showed lines from a guess
(`HighlightCache.wants`), the shell asks for the catch-up of that tab (`kick`, called by the
shared loop right after `prepareFrame`): one task per tab at a time. Its answer
(`AppMsg.lexAhead`) is taken by the tab that asked for it (the job's number, `State.nextJob`, which
is never given twice) and adopted when it is for the tab's text (`answer`); when edits came in
meanwhile and the tab still shows guessed lines, it is the seed of the next task, through the
change the version log holds since then (`LexAhead.rebase`).
-/

namespace Ideil.UI

open Ideil.Core

namespace RunLexAhead

/-- A catch-up not answered after this many milliseconds is given up (its answer was lost), so a
new one may start. -/
def lostMs : Nat := 30000

/-- The catch-up job of `d` (the tab of `path`) at clock `now`, as job number `job`, when its last
frame showed guessed lines and no task is computing one: the tab marked as waiting for that job,
and the job. -/
def kickDoc (now job : Nat) (d : EditorDoc) : EditorDoc × Option AppJob :=
  if !(d.kind matches .text) || !d.hl.wants then (d, none) else
  if d.lexAhead?.any fun (_, t) => now < t + lostMs then (d, none) else
  let seed : LexAhead.Seed :=
    { hl := d.hl, math := d.math, kind := d.math.kind, lines := d.buf.lines, gen := d.hl.gen, job }
  ({ d with lexAhead? := some (job, now) }, some (.lexAhead d.doc.path seed))

/-- `kickDoc` for the active tab of `s` with a new job number (`State.nextJob`, taken only when a
job is asked for). -/
private def kickCur (s : State) : State × Option AppJob :=
  let (s', job) := s.nextJob
  match kickDoc s.nowMs job s.cur with
  | (_, none) => (s, none)
  | (d, some j) => (s'.modifyDoc fun _ => d, some j)

/-- The catch-up jobs the last frame wants: for the active tab of each editor group
(`prepareFrame` brings only those up to date). -/
def kick (s : State) : State × Array AppJob :=
  let (s, j₁) := kickCur s
  if !s.isSplit then (s, j₁.toArray) else
  let (o, j₂) := kickCur s.swapped
  (o.swapped, j₁.toArray ++ j₂.toArray)

/-- What answer `a` does to the tab `d` that asked for it: adopted when the tab is still at its
version (the guessed window goes, the math cache is the answer's when the preview's kind is the
same); when the tab moved on and still shows guessed lines, the next task from the answer
(`LexAhead.rebase`) as job number `job`; else dropped (the next frame asks again from the tab's
own caches if it needs to). -/
def answerDoc (now job : Nat) (a : LexAhead.Answer) (d : EditorDoc) : EditorDoc × Option AppJob :=
  let d := { d with lexAhead? := none }
  if d.hl.lang != a.hl.lang then (d, none) else
  if d.hl.gen == a.gen then
    let math := if a.math.kind == d.math.kind && a.math.kind != .none then a.math else d.math
    ({ d with hl := d.hl.adopt a.hl, math := { math with provSpans := #[], provStarts := #[] } },
      none)
  else if !d.hl.wants then (d, none) else
  ({ d with lexAhead? := some (job, now) },
    some (.lexAhead d.doc.path (LexAhead.rebase a d.hl d.math.kind job)))

/-- The catch-up answer `a` arrived (`AppMsg.lexAhead`, asked for by the tab of `path`): applied to
the tab that waits for its job, whatever its path is now (`answerDoc`). A job number is never given
twice, so a tab closed and opened again under the same path, which counts its versions from 0
again, never takes the answer of the text that was closed, and a tab saved under another name
while its job ran still takes its own (dropped or rebased there, so the next one may start at
once). An answer nobody waits for is dropped. -/
def answer (s : State) (_path : System.FilePath) (a : LexAhead.Answer) : State × Array Cmd :=
  let waits (d : EditorDoc) := (d.lexAhead?.map (·.1)) == some a.job
  let step (s : State) (docs : Array EditorDoc) : State × Array EditorDoc × Array Cmd :=
    docs.foldl (init := (s, #[], #[])) fun (s, out, cs) d =>
      if !waits d then (s, out.push d, cs) else
      let (s', job) := s.nextJob
      let (d, j?) := answerDoc s.nowMs job a d
      ((if j?.isSome then s' else s), out.push d, cs ++ (j?.map Cmd.io).toArray)
  let (s, docs, c₁) := step s s.docs
  match s.other? with
  | none => ({ s with docs }, c₁)
  | some g =>
    let (s, gd, c₂) := step s g.docs
    ({ s with docs, other? := some { g with docs := gd } }, c₁ ++ c₂)

end RunLexAhead

end Ideil.UI
