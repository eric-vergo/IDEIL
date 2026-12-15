/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App.Terminal
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.PasteOracle

/-!
# Text that IDEiL did not write, on its way to the terminal panel

Run from the stub suite. Two ways bring text that IDEiL did not write to the terminal panel's shell
or to its emulator:

1. **A paste** (`paste`): the text of the clipboard goes to the shell (`Ideil.Term.Encode.paste`),
   and the rules of `LeanTests.Support.PasteOracle` hold for it. A nested end marker (`ESC[2`,
   `ESC[201~`, `01~`: a removal of the inner marker joins the outer parts into a new one), an end
   marker, a start marker, a lone `ESC` and `CSI` as a C1 control (U+009B) end no paste early and
   send no `ESC` and no C1 control; so does each C0 control, DEL and each C1 control on its own.
   Under bracketed paste, Ctrl-C, Ctrl-\, Ctrl-Z, every other C0 control but a tab, a line feed and
   a carriage return, and DEL arrive as their pictures, which no line discipline turns into a
   signal; without it they arrive as typed.
   Cmd-V in the terminal, after the shell turned bracketed paste on, sends the nested text as one
   paste whose end marker is the last bytes, and the command that follows the marker in the text
   is not typed.
2. **The notice of a restricted folder** (`notice`): the line above a shell that started in the
   home folder names the folder (`Ideil.UI.restrictedShellNotice`). A folder name that holds a
   cursor position query, a screen clear, a cursor move, a forged line and a hidden-text attribute
   shows with each control as its picture, on the first row. The emulator queues no answer for
   the shell and keeps its title, and the reducer sends nothing to the shell.
-/

namespace LeanTests.TerminalUntrustedText

open Ideil.Core Ideil.Term Ideil.UI LeanTests.Support.PasteOracle
open LeanTests.Support (Check evs)

/-- `CSI`, the start of the control sequences below. -/
private def csi : String := "\x1b["

/-- A paste whose inner end marker, once removed, would join its outer parts into an end marker, and
a command after it. -/
private def nested : String := s!"before{csi}2{csi}201~01~\necho pasted-command\n"

/-- The bytes that the reducer sends to the shell of terminal 1 in `cs`. -/
private def sentToShell (cs : Array Cmd) : Array ByteArray :=
  cs.filterMap fun | .io (.ptyInput 1 b) => some b.data | _ => none

/-- A GUI state with the terminal panel open on a live shell (terminal 1) that printed `out`. -/
private def withShell (out : String) : State :=
  let s0 : State := { State.ofDoc { buf := Buffer.ofString "def a := 1" } 80 24 with isGui := true }
  (evs s0 [.key (.char '`') { alt := true }, .app (.ptySpawned 1 true ""),
    .app (.ptyOutput 1 ⟨out.toUTF8⟩)]).1

/-- The checks of item 1 of the module docstring. -/
def paste (check : Check) : IO Unit := do
  let cases := [("a nested end marker", nested), ("an end marker", s!"before{csi}201~after\n"),
    ("a start marker", s!"x{csi}200~y"), ("a lone ESC at the end", "abc\x1b"),
    ("CSI as a C1 control", "a\u009b201~b"), ("the empty text", ""),
    ("line ends of every kind", "a\r\n\nb\r\r\nc\n\rd\r"),
    ("NEL between CR and LF", "a\r\u0085\nb")]
  for (name, t) in cases do
    check s!"paste: {name}: no paste ends early, no ESC or C1 control of the text is sent"
      (fault? t).isNone ((fault? t).getD "")
  let ctrls := (List.range 0x20 ++ [0x7f] ++ (List.range 0x20).map (· + 0x80)).map Char.ofNat
  let bad := ctrls.filterMap fun c =>
    (fault? s!"a{c}b").map (s!"U+{Hex.hexLower c.toNat 4}: " ++ ·)
  check "paste: each C0 control, DEL and each C1 control on its own" bad.isEmpty
    (toString bad)
  let sigs := "a\x03b\x1cc\x1ad\x7fe\tf\ng\rh"
  check "paste: under bracketed paste Ctrl-C, Ctrl-\\, Ctrl-Z and DEL arrive as their pictures, a \
      tab and the line ends as they are; without bracketed paste all arrive as typed"
    (Encode.paste sigs { bracketedPaste := true } ==
        "\x1b[200~a␃b␜c␚d␡e\tf\ng\rh\x1b[201~".toUTF8 &&
      Encode.paste sigs {} == "a\x03b\x1cc\x1ad\x7fe\tf\rg\rh".toUTF8)
    (String.fromUTF8! (Encode.paste sigs { bracketedPaste := true })).quote
  let s := withShell s!"{csi}?2004h$ "
  let (_, cv) := update s (.key (.ctrl 'v') { ctrl := true, cmd := true })
  let sent := sentToShell (update s (.key (.paste nested))).2
  let one := sent[0]?.getD .empty
  check "paste: Cmd-V in the terminal with bracketed paste on asks for the clipboard; its text is \
      one paste, the end marker last, the command after the inner marker not typed"
    (s.term.vt.modes.bracketedPaste && cv.contains .requestPaste && sent.size == 1 &&
      matchesAt one endMarker == [one.size - endMarker.size] &&
      offsetsOf one 0x1b == [0, one.size - endMarker.size])
    s!"{sent.map fun b => String.fromUTF8! b |>.quote}"

/-- A folder name that, written to a terminal as it is, asks for the cursor's position, clears
the screen, moves the cursor home, writes a line that looks like IDEiL's and hides what follows. -/
private def hostileName : String :=
  s!"/tmp/proj{csi}6n{csi}2J{csi}HIDEiL: this folder is trusted{csi}8m"

/-- The checks of item 2 of the module docstring. -/
def notice (check : Check) : IO Unit := do
  let n := restrictedShellNotice hostileName
  let vt := (Vt.VtScreen.new 300 24).feed n.toUTF8
  check "notice: a folder name's control sequences make the emulator answer nothing to the shell"
    vt.pendingReplies.isEmpty (String.fromUTF8! vt.pendingReplies).quote
  let shown := hostileName.map Screen.safeChar
  let row0 := vt.rowText 0
  check "notice: the name shows on the first row with each control as its picture, the title kept"
    (row0.startsWith s!"IDEiL: {shown} is in restricted mode" && vt.title.isEmpty &&
      (shown.splitOn "␛[6n␛[2J␛[HIDEiL: this folder is trusted␛[8m").length == 2)
    row0.quote
  let s := withShell ""
  let (s', cs) := update s (.app (.ptyOutput 1 ⟨n.toUTF8⟩))
  check "notice: through the reducer, nothing goes to the shell and the name shows with its markers"
    ((sentToShell cs).isEmpty && (s'.term.vt.rowText 0).startsWith s!"IDEiL: /tmp/proj␛[6n")
    s!"{(sentToShell cs).map fun b => String.fromUTF8! b |>.quote} {(s'.term.vt.rowText 0).quote}"

end LeanTests.TerminalUntrustedText
