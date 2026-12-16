/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/
import Ideil.UI.AccessibleText
import LeanTests.Support.Check

/-!
# Logical source text, accessible selection and editing
-/

namespace AccessibleText

open Ideil.Core Ideil.UI Ideil.UI.AccessibleText
open LeanTests.Support (Check)

private def source (t : String) : State :=
  (State.ofDoc { buf := Buffer.ofString t }).withUids

private def view (s : State) (cache : Option Index := none) : Option Snapshot :=
  snapshot? s (layout s) (render s s.cols s.rows) 7 cache

private def value (v : Snapshot) : Option String :=
  v.index.get.string? ⟨0, v.index.get.length⟩

private def ranges (check : Check) : IO Unit := do
  let some v := view (source "a𝔸\nβ") | throw (IO.userError "missing source")
  let x := v.index.get
  check "source lines include LF and supplementary math has two units"
    (x.length == 5 && x.line? 0 == some ⟨0, 4⟩ && x.line? 1 == some ⟨4, 1⟩ &&
      (x.line? 2).isNone && x.string? ⟨1, 3⟩ == some "𝔸\n" &&
      x.position? 3 == some ⟨0, 2⟩ && x.position? 4 == some ⟨1, 0⟩) ""
  check "reject missing indices, split pairs and overruns at either end"
    ((Range.ofNative? (-1) 0).isNone && (Range.ofNative? 0 (-1)).isNone &&
      (Range.ofNative? 0x7fffffffffffffff 0).isNone &&
      #[⟨1, 1⟩, ⟨2, 1⟩, ⟨2, 0⟩, ⟨6, 0⟩, ⟨1, 2^64 - 1⟩].all
        (fun r => (x.string? r).isNone)) ""
  for t in ["", "\n", "𝔸𝔹\n", "x\tβ", "e\u0301👩\u200d💻"] do
    let some w := view (source t) (some x) | throw (IO.userError "missing source")
    let y := w.index.get
    check "exact value and empty EOF range"
      (value w == some t && y.string? ⟨y.length, 0⟩ == some "") t
    for i in [0:y.lines.size] do
      for j in [0:y.lines[i]!.length + 1] do
        let p : Pos := ⟨i, j⟩
        check "scalar boundaries round trip" (((y.offset? p).bind y.position?) == some p) t
  let some emoji := view (source "e\u0301👩\u200d💻") | throw (IO.userError "missing source")
  check "combining text and joined emoji retain every scalar"
    (emoji.index.get.string? ⟨0, 2⟩ == some "e\u0301" &&
      emoji.index.get.string? ⟨2, 5⟩ == some "👩\u200d💻") ""

private def editing (check : Check) : IO Unit := do
  let s := (source "a𝔸\nβ").setAnchor (some ⟨1, 1⟩)
  let some v := view s | throw (IO.userError "missing selection")
  check "reverse multiline selection keeps the insertion line"
    (v.selection? == some ⟨0, 5⟩ && v.caret.line == 0) ""
  check "split surrogate setter fails" ((v.select? s 7 ⟨1, 1⟩).isNone) ""
  let some (st, _) := v.select? s 7 ⟨1, 3⟩ | throw (IO.userError "selection refused")
  let some w := view st (some v.index.get) | throw (IO.userError "missing selected text")
  check "explicit selection spans the separator"
    (w.selection? == some ⟨1, 3⟩ && st.buf.cur == ⟨1, 0⟩ && st.anchor == some ⟨0, 1⟩) ""
  let some (edited, cmds) := w.replace? st 7 "z" | throw (IO.userError "edit refused")
  check "replace selected text and undo once"
    (edited.buf.toString == "azβ" && edited.anchor.isNone &&
      cmds.any (fun | .docChanged => true | _ => false) &&
      edited.doUndo.1.buf.toString == "a𝔸\nβ") ""
  let some (atEnd, _) := w.select? st 7 ⟨5, 0⟩ | throw (IO.userError "EOF refused")
  check "empty range at EOF clears the anchor"
    (atEnd.anchor.isNone && atEnd.buf.cur == ⟨1, 1⟩) ""
  let ro := st.modifyDoc fun d => { d with readOnly := true }
  let some locked := view ro | throw (IO.userError "missing read-only tab")
  check "read-only permits selection only"
    ((locked.select? ro 7 ⟨1, 2⟩).isSome && (locked.replace? ro 7 "x").isNone) ""
  let split := { st with other? := some { docs := #[{ st.cur with uid := 99 }] } }
  let some other := view split.inactiveLook | throw (IO.userError "missing other tab")
  check "inactive group has text without focus"
    (!other.focused && other.group != w.group && value other == value w &&
      (other.replace? split.inactiveLook 7 "x").isNone) ""
  for changed in [st.modifyDoc (fun d => { d with editGen := d.editGen + 1 }),
      st.modifyDoc (fun d => { d with uid := 99 }), st.setAnchor none, atEnd, edited,
      { st with activeGroup := 1 }, (split.focusGroup 1).1, { st with focus := .panel },
      { st with find? := some { focused := true } }, { st with mode := .help },
      st.openDialog (State.closeDialogFor "a"), { st with composition := { text := "x" } }] do
    check "reject changes of source, generation, selection or focus"
      ((w.select? changed 7 ⟨0, 0⟩).isNone && (w.replace? changed 7 "x").isNone) ""
  check "reject an earlier publication after focus returns"
    ((w.select? st 8 ⟨1, 0⟩).isNone && (w.replace? st 8 "x").isNone) ""
  check "no source area for a welcome tab"
    ((view (State.ofDoc { kind := .welcome, uid := 99 })).isNone) ""

private def composition (check : Check) : IO Unit := do
  let s := ((source "𝔸e!").move (·.setCursor ⟨0, 2⟩)).1
  let st := (s.update (.compose { text := "か𝔹", start := 1, len := 1, replaces := 1 })).1
  let some v := view st | throw (IO.userError "missing marked text")
  check "mark covers one scalar and selects the supplementary clause"
    (value v == some "𝔸か𝔹!" && v.selection? == some ⟨3, 2⟩ &&
      st.buf.toString == "𝔸e!" && (v.replace? st 7 "x").isNone &&
      (v.select? st 7 ⟨0, 0⟩).isNone) ""
  let canceled := (st.update (.compose {})).1
  let committed := ((canceled.update (.replace 1)).1.updateKey (.char 'é')).1
  check "cancel restores source and commit replaces the held letter"
    (((view canceled).bind value) == some "𝔸e!" &&
      ((view committed).bind value) == some "𝔸é!") ""

/-- Exercise UTF-16 requests, keyboard focus, marked text, selection, editing and undo. -/
def run (check : Check) : IO Unit := do
  ranges check
  editing check
  composition check
  let s := (source "hidden\nA\tβxyz\nend").setScroll 1 1
  let l := layout s
  let shown := visibleSource s { l with text := { l.text with w := 2, h := 1 } }
  check "scroll excludes rows and columns outside the viewport"
    (shown == #[(⟨1, 1⟩, ⟨1, 3⟩)]) (reprStr shown)

end AccessibleText
