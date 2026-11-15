/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Codicon
import Ideil.Term.Screen
import Ideil.UI.State

/-!
# File and symbol icons

VS Code's default file icon theme (Seti) draws coloured glyphs of its own font; IDEiL draws Codicons
(the vendored font, `docs/THIRD-PARTY.md`) in Seti's colours: a small mapping by extension
(`docs/decisions/WP5-V3-chrome.md`, "Icons"). Folders: `folder` / `folder-opened` in the icon
colour. -/

namespace Ideil.UI.PxIcons

open Ideil.Term

/-- The colour with the 24-bit value `v` as `0xRRGGBB`. -/
def rgb (v : Nat) : Color :=
    .rgb (v / 65536 % 256).toUInt8 (v / 256 % 256).toUInt8 (v % 256).toUInt8

-- Seti's palette (vscode/extensions/theme-seti: blue, yellow, purple, grey, green, orange, red)
/-- Seti's blue (`519ABA`), the file icons' colour. -/
def blue : Color := rgb 0x519ABA
/-- Seti's yellow (`CBCB41`), the file icons' colour. -/
def yellow : Color := rgb 0xCBCB41
/-- Seti's purple (`A074C4`), the file icons' colour. -/
def purple : Color := rgb 0xA074C4
/-- Seti's grey (`6D8086`), the file icons' colour. -/
def grey : Color := rgb 0x6D8086
/-- Seti's green (`8DC149`), the file icons' colour. -/
def green : Color := rgb 0x8DC149
/-- Seti's orange (`E37933`), the file icons' colour. -/
def orange : Color := rgb 0xE37933
/-- Seti's red (`CC3E44`), the file icons' colour. -/
def red : Color := rgb 0xCC3E44

/-- The code point of the `file` codicon. -/
def cpFile : Nat := Codicon.cp "file"
/-- The code point of the `file-code` codicon. -/
def cpFileCode : Nat := Codicon.cp "file-code"
/-- The code point of the `markdown` codicon. -/
def cpMarkdown : Nat := Codicon.cp "markdown"
/-- The code point of the `json` codicon. -/
def cpJson : Nat := Codicon.cp "json"
/-- The code point of the `file-media` codicon. -/
def cpMedia : Nat := Codicon.cp "file-media"
/-- The code point of the `gear` codicon. -/
def cpGear : Nat := Codicon.cp "gear"
/-- The code point of the `globe` codicon. -/
def cpGlobe : Nat := Codicon.cp "globe"
/-- The code point of the `folder` codicon. -/
def cpFolder : Nat := Codicon.cp "folder"
/-- The code point of the `folder-opened` codicon. -/
def cpFolderOpen : Nat := Codicon.cp "folder-opened"
/-- The code point of the `diff` codicon. -/
def cpDiff : Nat := Codicon.cp "diff"
/-- The code point of the `open-preview` codicon. -/
def cpPreview : Nat := Codicon.cp "open-preview"

/-! ### Shared by the pixel painters -/

/-- The code point of the `close` codicon. -/
def cpClose : Nat := Codicon.cp "close"
/-- The code point of the `chevron-right` codicon. -/
def cpChevR : Nat := Codicon.cp "chevron-right"
/-- The code point of the `chevron-down` codicon. -/
def cpChevD : Nat := Codicon.cp "chevron-down"
/-- The code point of the `refresh` codicon. -/
def cpRefresh : Nat := Codicon.cp "refresh"

/-- The pointer (`State.hoverPt`) is over `r`. -/
def hovered (s : State) (r : PxRect) : Bool := s.hoverPt.any fun (x, y) => r.contains x y

/-- The scroll sliders' fade-out after the last scroll (ms). -/
def sliderFadeMs : Nat := 800

/-- The alpha the sliders are drawn at (VS Code's `#A8A9AA85`: 133 of 255). -/
def sliderAlpha : Nat := 133

/-- A slider colour V2 blended onto the editor background at VS Code's alpha (`#A8A9AA85`: 133)
back to its raw colour, so it is drawn translucent over the text (alpha 133). -/
def sliderUnblend (c bg : Color) : Color :=
  match c, bg with
  | .rgb r g b, .rgb r0 g0 b0 =>
    let f (v v0 : UInt8) : UInt8 :=
      let x : Int := v0.toNat + ((v.toNat : Int) - v0.toNat) * 255 / 133
      (max 0 (min 255 x)).toNat.toUInt8
    .rgb (f r r0) (f g g0) (f b b0)
  | c, _ => c
/-- The code point of the `symbol-color` codicon. -/
def cpPaint : Nat := Codicon.cp "symbol-color"
/-- The code point of the `home` codicon. -/
def cpHome : Nat := Codicon.cp "home"
/-- The code point of the `terminal` codicon. -/
def cpTerminal : Nat := Codicon.cp "terminal"

/-- The lower-cased extension of a file name (`""`: none). -/
def ext (name : String) : String :=
  match (name.splitOn ".").getLast? with
  | some e => if (name.splitOn ".").length > 1 then e.toLower else ""
  | none => ""

/-- The icon and its colour for a file name. -/
def ofName (name : String) : Nat × Color :=
  match ext name with
  | "lean" => (cpFileCode, blue)
  | "md" | "markdown" => (cpMarkdown, blue)
  | "json" => (cpJson, yellow)
  | "toml" | "yaml" | "yml" | "ini" | "conf" => (cpGear, grey)
  | "png" | "jpg" | "jpeg" | "gif" | "svg" | "webp" | "bmp" | "ico" => (cpMedia, purple)
  | "html" | "htm" => (cpFileCode, orange)
  | "css" => (cpFileCode, blue)
  | "js" | "ts" => (cpFileCode, yellow)
  | "py" => (cpFileCode, blue)
  | "sh" | "bash" | "zsh" => (cpTerminal, grey)
  | "c" | "h" | "m" => (cpFileCode, blue)
  | "txt" | "log" => (cpFile, grey)
  | _ =>
    if name == "lakefile.lean" || name == "lean-toolchain" then (cpGear, grey) else (cpFile, grey)

/-- A folder's icon (open / closed), in the icon colour `c`. -/
def folder (open_ : Bool) : Nat := if open_ then cpFolderOpen else cpFolder

end Ideil.UI.PxIcons
