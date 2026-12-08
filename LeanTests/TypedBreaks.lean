/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.InlineCompose
import LeanTests.InteractionLeftovers

/-!
# A line break and a tab typed outside a key event

A stub-suite unit (`docs/design/native-view.md`, "Line breaks and tabs"). The native view sends a
line break or a tab that comes outside a key event (dictation's "new line" and "tab", an input
method) as typed text, which decodes to `Event.typedBreak` or `Event.typedTab`, never to the Return
or Tab key. As in VS Code:

1. With the completion popup open, a typed line break closes the popup without its suggestion and
   breaks the line with the editor's indent rule: the typed word stays as it is. A typed tab closes
   the popup and inserts the editor's tab. The Return and Tab keys accept the suggestion instead.
2. Without a popup, the edit is the one that the Return or Tab key makes, also over a selection;
   a pending chord is cancelled, as typed text cancels it.
3. The quick pick, the find widget, the rename input and the Explorer's name input ignore a typed
   line break: their text stays, nothing is accepted, the document does not change.
4. The terminal gets the Return and Tab that the keyboard gives.
5. The count of the view's text messages: a typed line break that the editor took is a taken
   message (`Composition.tookText`), so the GUI counts no move of the caret for it and gives the
   view the new line's text with the count of every message, the break included. The same holds for
   a typed tab. Neither is a taken message over a selection, in the quick pick or in a read-only
   tab, nor a tab that expands a pending abbreviation: the caret does not move by the editor's tab
   alone.
-/

namespace TypedBreaks

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)
open InlineCompose (withComposition after typeText)

/-- A GUI state on `/w/a.lean` with the text `txt`, the caret at the end of line `line`. -/
def onText (txt : String) (line : Nat := 0) : State :=
  let s := withComposition {}
  let b := Buffer.ofString txt
  s.setBuf (b.setCursor ⟨line, (b.getLine line).length⟩)

/-- `s` with the completion popup open for the word before the caret, on the suggestions `sub`,
`succ` and `sub_eq`, the word starting at `start` on the caret's line. -/
def withPopup (s : State) (start : Nat) : State :=
  let items : Array UICompletionItem :=
    #[{ label := "sub", kind := "function" }, { label := "succ", kind := "function" },
      { label := "sub_eq", kind := "theorem" }]
  let c := (CompletionState.make items ⟨s.buf.cur.line, start⟩ s.buf).get!
  { s with completion? := some c }

/-- The lines of the active buffer. -/
def lines (s : State) : List String := s.cur.buf.lines.toList

/-- Checks with the completion popup open, and of the edit without it. -/
def editor (check : Check) : IO Unit := do
  let s0 := withPopup (onText "  exact Nat.su") 12
  check "typed break: the popup is open on the typed word" s0.completion?.isSome ""
  let (sb, _) := s0.update .typedBreak
  check "typed break: with the popup open, the line breaks with its indent, the word unchanged"
    (lines sb == ["  exact Nat.su", "  "] && sb.cur.buf.cur == ⟨1, 2⟩) s!"{lines sb}"
  check "typed break: the popup closes without its suggestion" sb.completion?.isNone ""
  let (se, _) := s0.update (.key .enter {})
  check "typed break: the Return key accepts the suggestion instead"
    ((lines se).head? == some "  exact Nat.sub") s!"{lines se}"
  -- the same edit as the Return key without a popup
  let (sr, _) := { s0 with completion? := none }.update (.key .enter {})
  check "typed break: the edit is the Return key's without a popup" (lines sb == lines sr)
    s!"{lines sb} {lines sr}"
  let (st, _) := s0.update .typedTab
  let (sk, _) := { s0 with completion? := none }.update (.key .tab {})
  check "typed tab: with the popup open, the editor's tab goes in, the popup closes"
    (lines st == ["  exact Nat.su  "] && lines st == lines sk && st.completion?.isNone)
    s!"{lines st} {lines sk}"
  let (sa, _) := s0.update (.key .tab {})
  check "typed tab: the Tab key accepts the suggestion instead"
    ((lines sa).head? == some "  exact Nat.sub") s!"{lines sa}"
  -- over a selection: the selection goes, as the Return key does
  let ss := after (onText "abcd") #[.key .left { shift := true }, .key .left { shift := true }]
  let (sx, _) := ss.update .typedBreak
  check "typed break: over a selection, the selection is replaced by the break"
    (lines sx == ["ab", ""]) s!"{lines sx}"
  -- a pending chord: typed text cancels it, and the break goes in
  let sc := after (onText "ab") #[.key (.ctrl 'k') { ctrl := true, cmd := true }]
  let (sd, _) := sc.update .typedBreak
  check "typed break: a pending chord is cancelled and the line breaks"
    (sc.chord?.isSome && sd.chord?.isNone && lines sd == ["ab", ""]) s!"{lines sd}"

/-- Checks that the single-line inputs ignore a typed line break. -/
def inputs (check : Check) : IO Unit := do
  let s0 := onText "def a := 1"
  -- the command palette
  let (sp, _) := Command.palette.run s0
  let sp := after sp (typeText "sa")
  let (sq, cq) := sp.update .typedBreak
  let query (s : State) : Option String := match s.overlay with
    | some (.quickPick q) => some q.query | _ => none
  check "typed break: the quick pick ignores it"
    (query sp == some "sa" && query sq == some "sa" && cq.isEmpty && lines sq == lines s0)
    s!"{query sq} {cq.size}"
  -- the find widget, focused, with a query: no next match, the query and the caret stay
  let sf := after (onText "ab ab ab") #[.key (.ctrl 'f') { ctrl := true, cmd := true }]
  let sf := after sf (typeText "ab")
  let (sg, _) := sf.update .typedBreak
  let fq (s : State) : Option (String × Bool) := s.find?.map fun f => (f.query, f.focused)
  check "typed break: the find widget ignores it"
    (fq sf == some ("ab", true) && fq sg == fq sf && sg.cur.buf.cur == sf.cur.buf.cur &&
      sg.selection? == sf.selection? && lines sg == ["ab ab ab"])
    s!"{fq sg} {repr sg.cur.buf.cur} {repr sf.cur.buf.cur}"
  -- the rename input (Rename Symbol's box)
  let sn := s0.openQuickPick (.input State.renamePrompt fun _ => some .rename) (query := "b")
  let (so, co) := sn.update .typedBreak
  -- the commands of an event that does nothing here (the first step's listing of the tree)
  let (_, cn) := sn.update (.compose {})
  check "typed break: the rename input ignores it"
    (query so == some "b" && so.pickAccepted?.isNone && co == cn && lines so == lines s0)
    s!"{query so} {repr co}"
  -- the Explorer's name input
  let (st, _) := InteractionLeftovers.treeState.update (.app (.command .treeNewFile))
  let (su, cu) := st.update .typedBreak
  check "typed break: the Explorer's name input ignores it"
    (st.treeInline?.isSome && su.treeInline?.isSome && cu.isEmpty &&
      (su.treeInline?.map (·.op)) == (st.treeInline?.map (·.op))) s!"{cu.size}"

/-- Checks that the terminal gets the Return and the Tab of the keyboard. -/
def terminal (check : Check) : IO Unit := do
  let s0 : State := { State.ofDoc { buf := Buffer.ofString "def a := 1" } 80 24 with isGui := true }
  let st := after s0 #[.key (.char '`') { alt := true }, .app (.ptySpawned 1 true "")]
  let (_, cb) := st.update .typedBreak
  let (_, ce) := st.update (.key .enter {})
  let (_, ct) := st.update .typedTab
  let (_, ck) := st.update (.key .tab {})
  check "typed break: the terminal gets the keyboard's Return"
    (st.termCaptures && cb == ce && cb == #[.io (.ptyInput 1 ⟨"\r".toUTF8⟩)]) s!"{repr cb}"
  check "typed tab: the terminal gets the keyboard's Tab" (ct == ck && !ct.isEmpty) s!"{repr ct}"

/-- Checks of the count of the view's text messages for a typed line break. -/
def counted (check : Check) : IO Unit := do
  let took (s : State) (e : Event) : Bool := Composition.tookText s (s.update e).1 e
  let s0 := onText "  x := 1"
  check "typed break: the editor took it" (took s0 .typedBreak) ""
  check "typed tab: the editor took it" (took s0 .typedTab) ""
  let ss := after (onText "abcd") #[.key .left { shift := true }]
  check "typed break: over a selection it is not a taken message" (!took ss .typedBreak) ""
  let (sp, _) := Command.palette.run s0
  check "typed break: in the quick pick it is not a taken message" (!took sp .typedBreak) ""
  -- a typed tab is taken only where the caret moves on its line by the editor's tab alone
  check "typed tab: over a selection it is not a taken message" (!took ss .typedTab) ""
  check "typed tab: in the quick pick it is not a taken message" (!took sp .typedTab) ""
  let ro := s0.modifyDoc fun d => { d with readOnly := true }
  check "typed tab: in a read-only tab it is not a taken message" (!took ro .typedTab) ""
  let sa := after (onText "") (typeText "\\to")
  let (sx, _) := sa.update .typedTab
  check "typed tab: it expands a pending abbreviation, and it is not a taken message"
    (sa.cur.abbrev?.isSome && lines sx == ["→"] && !took sa .typedTab) s!"{lines sx}"
  check "typed break: a text message, after which the view gets the text before the caret"
    (Composition.isTextMessage .typedBreak && Composition.isTextMessage .typedTab &&
      Composition.refreshes .typedBreak && Composition.refreshes .typedTab) ""
  -- through the GUI's loop: the count that the view gets grows by one for the break, and no move
  let (r, b) ← PixelChrome.pxShell 1440 900
  let pushes : IO (Array String) := return (← Stub.take r).filter (·.startsWith "ime-rect ")
  let stepWith (sh : Shell) (es : Array Event) : IO (Option Shell) := do
    r.events.set es
    IdeilGui.step b {} sh
  let some sh ← stepWith { st := onText "x" } #[] | check "count: first frame" false ""
  let some sh ← stepWith sh (typeText "ab") | check "count: typed text" false ""
  let _ ← pushes
  let some sh ← stepWith sh #[.typedBreak, .key (.char 'c') {}] | check "count: break" false ""
  let broke ← pushes
  check "typed break: the view gets the new line's text and a count with the break taken"
    (broke.back?.any (·.endsWith " 4 c") && sh.imeTaken == 4 && sh.imeMoved == 0)
    s!"{broke} {sh.imeTaken} {sh.imeMoved}"
  -- the same for a typed tab: the view gets the line's text, the editor's spaces in it
  let some sh ← stepWith { st := onText "x" } #[] | check "count: first frame" false ""
  let some sh ← stepWith sh (typeText "ab") | check "count: typed text" false ""
  let _ ← pushes
  let some sh ← stepWith sh #[.typedTab, .key (.char 'c') {}] | check "count: tab" false ""
  let tabbed ← pushes
  let line := sh.st.cur.buf.getLine 0
  check "typed tab: the view gets the line's text and a count with the tab taken"
    (line.startsWith "xab " && line.endsWith "c" && tabbed.back?.any (·.endsWith s!" 4 {line}") &&
      sh.imeTaken == 4 && sh.imeMoved == 0) s!"{tabbed} {line} {sh.imeTaken} {sh.imeMoved}"

/-- The checks of the module. -/
def run (check : Check) : IO Unit := do
  editor check
  inputs check
  terminal check
  counted check

end TypedBreaks
