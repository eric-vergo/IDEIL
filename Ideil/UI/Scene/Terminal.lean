/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene.Build

/-!
# The terminal scene

The integrated terminal in the panel, with the output of a program. The output has these parts:

* the 8 standard and 8 bright colors, as foregrounds and backgrounds;
* 256-color and 24-bit runs;
* bold and reverse text;
* text in the colors of the terminal itself;
* a selection and the cursor.

Above the terminal is the editor, with a selection that it keeps when the terminal has the focus.
-/

namespace Ideil.UI.Scene.Terminal

open Ideil.Core Ideil.Term

/-- The output: one line for each kind of color (SGR sequences), then a prompt. -/
def output : String := Id.run do
  let esc := "\x1b["
  let mut out := s!"{esc}1mbold{esc}0m {esc}7mreverse{esc}0m {esc}4munderline{esc}0m\r\n"
  for i in [0:8] do
    out := out ++ s!"{esc}{30 + i}mfg{i}{esc}0m "
  out := out ++ "\r\n"
  for i in [0:8] do
    out := out ++ s!"{esc}{90 + i}mbr{i}{esc}0m "
  out := out ++ "\r\n"
  for i in [0:8] do
    out := out ++ s!"{esc}{40 + i}m bg{i} {esc}0m{esc}{100 + i}m br{i} {esc}0m"
  out := out ++ "\r\n"
  for i in [0:12] do
    out := out ++ s!"{esc}38;5;{16 + 18 * i}mi{16 + 18 * i}{esc}0m "
  out := out ++ "\r\n"
  for i in [0:8] do
    out := out ++ s!"{esc}38;2;{255 - 30 * i};{40 + 25 * i};{20 * i}mrgb{i}{esc}0m "
  out := out ++ "\r\n$ lake build"
  return out

/-- The editor's text above the terminal: a two-level block. -/
def text : String :=
  "def classify (n : Nat) : String :=\n  match n with\n  | 0 => \"zero\"\n  | k + 1 =>\n" ++
    "    if k == 0 then \"one\"\n    else \"more\"\n"

/-- The terminal scene at `sz`. The editor keeps a selection in the inner block when the terminal
has the focus (the selection unfocused, the indent guide of the block active). -/
def build (m : UiMetrics) (sz : Size) : State :=
  let sample := Build.doc "Sample.lean" text
  let sample := { sample with buf := sample.buf.setCursor ⟨4, 17⟩, anchor := some ⟨4, 7⟩ }
  let s := Build.atSize (Build.start #[sample] (Build.isPx sz)) m sz
  let s := Build.run s .toggleTerminal
  let b := Ideil.UI.Terminal.bodyRect (layout s)
  let vt := (Vt.VtScreen.new (max b.w 1) (max b.h 1)).feed output.toUTF8
  let t := { s.term with vt, alive := true, spawnRequested := false, selAnchor? := some (0, 0),
                         selHead := (0, 3) }
  Build.settle (s.setTerm t)

end Ideil.UI.Scene.Terminal
