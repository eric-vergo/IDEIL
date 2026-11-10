import Ideil.UI.Codicon
import Ideil.Term.Screen

/-!
# File and symbol icons (round 5 V3)

VS Code's default file icon theme (Seti) draws coloured glyphs of its own font; IDEIL draws Codicons
(the vendored font, `docs/THIRD-PARTY.md`) in Seti's colours: a small mapping by extension
(`docs/decisions/WP5-V3-chrome.md`, "Icons"). Folders: `folder` / `folder-opened` in the icon colour.
-/

namespace Ideil.UI.PxIcons

open Ideil.Term

def rgb (v : Nat) : Color := .rgb (v / 65536 % 256).toUInt8 (v / 256 % 256).toUInt8 (v % 256).toUInt8

-- Seti's palette (vscode/extensions/theme-seti: blue, yellow, purple, grey, green, orange, red)
def blue : Color := rgb 0x519ABA
def yellow : Color := rgb 0xCBCB41
def purple : Color := rgb 0xA074C4
def grey : Color := rgb 0x6D8086
def green : Color := rgb 0x8DC149
def orange : Color := rgb 0xE37933
def red : Color := rgb 0xCC3E44

def cpFile : Nat := Codicon.cp "file"
def cpFileCode : Nat := Codicon.cp "file-code"
def cpMarkdown : Nat := Codicon.cp "markdown"
def cpJson : Nat := Codicon.cp "json"
def cpMedia : Nat := Codicon.cp "file-media"
def cpGear : Nat := Codicon.cp "gear"
def cpGlobe : Nat := Codicon.cp "globe"
def cpFolder : Nat := Codicon.cp "folder"
def cpFolderOpen : Nat := Codicon.cp "folder-opened"
def cpDiff : Nat := Codicon.cp "diff"
def cpPreview : Nat := Codicon.cp "open-preview"
def cpBook : Nat := Codicon.cp "book"
def cpPaint : Nat := Codicon.cp "symbol-color"
def cpHome : Nat := Codicon.cp "home"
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
  | _ => if name == "lakefile.lean" || name == "lean-toolchain" then (cpGear, grey) else (cpFile, grey)

/-- A folder's icon (open / closed), in the icon colour `c`. -/
def folder (open_ : Bool) : Nat := if open_ then cpFolderOpen else cpFolder

end Ideil.UI.PxIcons
