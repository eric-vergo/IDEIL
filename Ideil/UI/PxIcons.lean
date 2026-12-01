/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Codicon
import Ideil.Term.Screen
import Ideil.UI.State.Nav
import Ideil.UI.State.Cmd
import Ideil.UI.State.Record
import Ideil.UI.FileIcons

/-!
# File and symbol icons

The default file icon theme of VS Code (Seti) draws colored glyphs of its own font. IDEiL draws
Codicons (the vendored font, `docs/THIRD-PARTY.md`) in the colors of Seti, with a small mapping by
extension (`docs/design/chrome.md`, "Icons"). Folders use `folder` and `folder-opened` in the icon
color.

The file icons that IDEiL draws itself (`Ideil.UI.FileIcon`, drawn by PILean at build time) replace
those glyphs when these three conditions are true:

* the shell stored them (`UiMetrics.fileIcons`);
* the `fileIcons` setting is not `glyph`;
* the backing scale is one for which they were drawn.

`iconOp` draws the bitmap (`ChromeOp.bitmap`), and otherwise the glyph. A name that the mapping does
not know keeps its glyph.
-/

namespace Ideil.UI.PxIcons

open Ideil.Term

/-- The color with the 24-bit value `v` as `0xRRGGBB`. -/
def rgb (v : Nat) : Color :=
    .rgb (v / 65536 % 256).toUInt8 (v / 256 % 256).toUInt8 (v % 256).toUInt8

-- Seti's palette (vscode/extensions/theme-seti: blue, yellow, purple, grey, green, orange, red)
/-- The blue of Seti (`519ABA`), a color of the file icons. -/
def blue : Color := rgb 0x519ABA
/-- The yellow of Seti (`CBCB41`), a color of the file icons. -/
def yellow : Color := rgb 0xCBCB41
/-- The purple of Seti (`A074C4`), a color of the file icons. -/
def purple : Color := rgb 0xA074C4
/-- The gray of Seti (`6D8086`), a color of the file icons. -/
def grey : Color := rgb 0x6D8086
/-- The green of Seti (`8DC149`), a color of the file icons. -/
def green : Color := rgb 0x8DC149
/-- The orange of Seti (`E37933`), a color of the file icons. -/
def orange : Color := rgb 0xE37933
/-- The red of Seti (`CC3E44`), a color of the file icons. -/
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

/-! ### Used by more than one pixel painter -/

/-- The code point of the `close` codicon. -/
def cpClose : Nat := Codicon.cp "close"
/-- The code point of the `chevron-right` codicon. -/
def cpChevR : Nat := Codicon.cp "chevron-right"
/-- The code point of the `chevron-down` codicon. -/
def cpChevD : Nat := Codicon.cp "chevron-down"
/-- The code point of the `refresh` codicon. -/
def cpRefresh : Nat := Codicon.cp "refresh"

/-- True if the pointer (`State.hoverPt`) is over `r`. -/
def hovered (s : State) (r : PxRect) : Bool := s.hoverPt.any fun (x, y) => r.contains x y

/-- The fade-out of the scroll sliders after the last scroll (ms). -/
def sliderFadeMs : Nat := 800

/-- The alpha of the sliders (`#A8A9AA85` of VS Code: 133 of 255). -/
def sliderAlpha : Nat := 133

/-- Changes a slider color `c`, blended onto the editor background `bg` at the alpha of VS Code
(`#A8A9AA85`: 133), back to its raw color. Thus the slider is drawn translucent over the text (alpha
133). -/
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

/-- The extension of a file name in lower case (`""` if there is none). -/
def ext (name : String) : String :=
  match (name.splitOn ".").getLast? with
  | some e => if (name.splitOn ".").length > 1 then e.toLower else ""
  | none => ""

/-- The icon and its color for a file name. -/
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

/-- The icon of a folder (open or closed), in the icon color `c`. -/
def folder (open_ : Bool) : Nat := if open_ then cpFolderOpen else cpFolder

/-- True if the drawn file icons are shown: the shell stored them, and the `fileIcons` setting is
not `glyph`. -/
def drawnOn (s : State) : Bool := s.uiMetrics.fileIcons && s.configSaved.fileIcons != some "glyph"

/-- True if the drawn icons for a light theme are used (the editor background is light). -/
def drawnLight (s : State) : Bool :=
  match s.theme.editor.bg with | .rgb r g b => r.toNat + g.toNat + b.toNat > 384 | _ => false

/-- The op that draws the icon of a file or folder, 16 points square, with its top-left corner at
(x, y). This is the drawn icon `fi` when it is shown (`drawnOn`, a backing scale of
`FileIcon.scales`). Otherwise, it is the glyph `cp` in color `c`. -/
def iconOp (s : State) (fi : Option FileIcon) (cp : Nat) (c : Color) (x y : Nat) : ChromeOp :=
  let dpi := (s.pxGeom.map (·.dpi)).getD 100
  let key := if drawnOn s then fi.bind fun i => FileIcon.key? i (drawnLight s) dpi else none
  match key with
  | some k => .bitmap k (x * 100 : Nat) (y * 100 : Nat) (FileIcon.pt * 100) (FileIcon.pt * 100)
      (.rgb 255 255 255)
  | none => .icon cp x y 16 c

end Ideil.UI.PxIcons
