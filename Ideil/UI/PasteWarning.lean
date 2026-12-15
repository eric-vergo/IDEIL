/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Config
import Ideil.UI.Dialog
import Ideil.Term.Screen

/-!
# The multi-line paste warning of the terminal panel

Without bracketed paste, a shell reads a paste as typed keys, and each line break of the text is
Enter: a text copied with a command on its second line runs that command. Before such a paste,
IDEiL asks, as VS Code does (`shouldPasteTerminalText` in VS Code's `terminalClipboard.ts`, with
the setting `terminal.integrated.enableMultiLinePasteWarning`; IDEiL's setting is
`enableMultiLinePasteWarning`, `MultiLinePaste`). `decide` is the rule:

* a text of one line goes to the shell at once;
* `never`: the text goes at once;
* `auto` (the default): the text goes at once when the shell turned bracketed paste on, which
  makes a pasted line break text. Without it, a text of two lines whose second line is blank sends
  its first line alone, without a line end, so it does not run; any other text asks;
* `always`: the text asks.

The question (`dialog`) has VS Code's words: `Are you sure you want to paste 3 lines of text into
the terminal?`, then `Preview:` and the first three lines, each cut at 30 characters with `…`,
and `…` when more lines follow. Its buttons are Paste (selected), Paste as one line (the text
without its line breaks, `oneLine`) and Cancel, and its check box *Do not ask me again* sets the
setting to `never` when the answer is a paste (`State.dialogRun`).

The lines of the text are those that the shell would see: IDEiL breaks them at `\r\n`, `\n` and
also at a carriage return alone, which is Enter too without bracketed paste (VS Code breaks them at
`\r\n` and `\n` only). The preview shows each line as a safe text (`Screen.safeText`), so a
control character of the clipboard shows as its picture.
-/

namespace Ideil.UI

open Ideil.Term

namespace PasteWarning

/-- The lines of `text`, broken at each `\r\n`, each `\n` and each `\r` alone. A text without a
line break is one line, the empty text among them. -/
def lines (text : String) : Array String :=
  let (done, cur, _) := text.foldl (init := (#[], "", false))
    fun (done, cur, afterCR) c =>
      if c == '\n' then (if afterCR then (done, cur, false) else (done.push cur, "", false))
      else if c == '\r' then (done.push cur, "", true)
      else (done, cur.push c, false)
  done.push cur

/-- True if `c` is a character that JavaScript's `String.prototype.trim` removes: its white space
and its line terminators. -/
def isTrimmed (c : Char) : Bool :=
  [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x1680, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000,
    0xFEFF].contains c.toNat || (0x2000 ≤ c.toNat && c.toNat ≤ 0x200A)

/-- What a paste into the terminal panel does. -/
inductive Decision where
  /-- Sends this text as the paste. -/
  | send (text : String)
  /-- Asks first, about a text of these lines (`dialog`). -/
  | ask (lines : Array String)
deriving Repr, BEq, Inhabited

/-- The rule of VS Code's `shouldPasteTerminalText` (module docstring) for a paste of `text`, with
the setting `setting`, when the shell turned bracketed paste on if `bracketed`. -/
def decide (setting : MultiLinePaste) (bracketed : Bool) (text : String) : Decision :=
  let ls := lines text
  if ls.size == 1 then .send text else
  match setting with
  | .never => .send text
  | .always => .ask ls
  | .auto =>
    if bracketed then .send text
    else if ls.size == 2 && (ls[1]?.getD "").all isTrimmed then .send (ls[0]?.getD "")
    else .ask ls

/-- `text` without its line breaks (`\r` and `\n`): what Paste as one line sends. -/
def oneLine (text : String) : String :=
  text.foldl (init := "") fun acc c => if c == '\r' || c == '\n' then acc else acc.push c

/-- The lines of the preview (VS Code's `displayItemsCount`). -/
def previewLines : Nat := 3

/-- The characters of a line of the preview before `…` (VS Code's `maxPreviewLineLength`). -/
def previewWidth : Nat := 30

/-- VS Code's question about a paste of `n` lines. -/
def message (n : Nat) : String :=
  s!"Are you sure you want to paste {n} lines of text into the terminal?"

/-- The label of the check box. -/
def dontAskLabel : String := "Do not ask me again"

/-- The preview of a text of the lines `ls`: `Preview:`, then the first `previewLines` lines,
each cut at `previewWidth` characters with `…`, as a safe text, then `…` when more lines follow. -/
def preview (ls : Array String) : Array String :=
  let cut (l : String) : String :=
    if l.length > previewWidth then String.ofList (l.toList.take previewWidth) ++ "…" else l
  #["Preview:"] ++ (ls.extract 0 previewLines).map (Screen.safeText ∘ cut) ++
    (if ls.size > previewLines then #["…"] else #[])

/-- The question about a paste of the lines `ls`: the message, the preview, the buttons Paste
(selected), Paste as one line and Cancel, and the check box *Do not ask me again*, clear. -/
def dialog (ls : Array String) : Dialog :=
  { title := "Paste", body := #[message ls.size] ++ preview ls,
    buttons := #[("Paste", .terminalPaste false), ("Paste as one line", .terminalPaste true),
      ("Cancel", .cancel)],
    sel := 0, check? := some (dontAskLabel, false) }

end PasteWarning

end Ideil.UI
