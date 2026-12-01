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
# Ask for the catch-up of the lexer and use it

The reducer side of `Ideil.UI.LexAhead`. After a frame that showed lines from a guess
(`HighlightCache.wants`), the shell asks for the catch-up of that tab (`kick`). The shared loop
calls `kick` immediately after `prepareFrame`. Each tab has one task at a time.

The tab that asked for the answer (`AppMsg.lexAhead`) takes it, by the job number (`State.nextJob`,
which is never given two times). The tab uses the answer when it is for the text of the tab
(`answer`). When edits came in during the task and the tab still shows guessed lines, the answer is
the seed of the next task. It goes through the change that the version log holds after the task
started (`LexAhead.rebase`).
-/

namespace Ideil.UI

open Ideil.Core

namespace RunLexAhead

/-- IDEiL stops the wait for a catch-up that does not answer in this many milliseconds (its answer
was lost). Then a new one can start. -/
def lostMs : Nat := 30000

/-- The catch-up job of `d` (the tab of `path`) at clock `now`, as job number `job`. It is made when
the last frame of the tab showed guessed lines, and no task calculates one. The value is the tab,
marked as it waits for that job, and the job. -/
def kickDoc (now job : Nat) (d : EditorDoc) : EditorDoc × Option AppJob :=
  if !(d.kind matches .text) || !d.hl.wants then (d, none) else
  if d.lexAhead?.any fun (_, t) => now < t + lostMs then (d, none) else
  let seed : LexAhead.Seed :=
    { hl := d.hl, math := d.math, kind := d.math.kind, lines := d.buf.lines, gen := d.hl.gen, job }
  ({ d with lexAhead? := some (job, now) }, some (.lexAhead d.doc.path seed))

/-- `kickDoc` for the active tab of `s`, with a new job number (`State.nextJob`, taken only when a
job is asked for). -/
private def kickCur (s : State) : State × Option AppJob :=
  let (s', job) := s.nextJob
  match kickDoc s.nowMs job s.cur with
  | (_, none) => (s, none)
  | (d, some j) => (s'.modifyDoc fun _ => d, some j)

/-- The catch-up jobs that the last frame wants, for the active tab of each editor group.
`prepareFrame` brings only those tabs up to date. -/
def kick (s : State) : State × Array AppJob :=
  let (s, j₁) := kickCur s
  if !s.isSplit then (s, j₁.toArray) else
  let (o, j₂) := kickCur s.swapped
  (o.swapped, j₁.toArray ++ j₂.toArray)

/-- What answer `a` does to the tab `d` that asked for it:

* When the tab is still at its version, the tab uses the answer. The guessed window goes away. The
  math cache comes from the answer when the kind of the preview is the same.
* When the tab moved on and still shows guessed lines, the answer gives the next task
  (`LexAhead.rebase`) as job number `job`.
* Otherwise, the answer is removed. The next frame asks again from the own caches of the tab, if
  necessary. -/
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

/-- The catch-up answer `a` arrived (`AppMsg.lexAhead`, asked for by the tab of `path`). It goes to
the tab that waits for its job, whatever its path is now (`answerDoc`).

A job number is never given two times. Thus a tab that was closed and opened again under the same
path counts its versions from 0 again. But it never takes the answer for the closed text. A tab
saved under another name during its job still takes its own answer. There the answer is removed or
rebased, so the next job can start at once. An answer that nothing waits for is removed. -/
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
