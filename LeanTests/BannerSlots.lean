/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App
import Ideil.UI.PxTrust
import Ideil.Project.ThemeImport
import LeanTests.TrustPrompt
import LeanTests.PixelHitPath
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# The restricted-mode banner's theme slots

Run from the stub suite (`LeanTests/StubUnits.lean`). VS Code's `banner.background`,
`banner.foreground` and `banner.iconForeground` are the theme slots `banner` and `bannerIcon`:

1. an imported theme that sets the keys gets its banner drawn in them: the band, the notice and
   the shield, in the pixel GUI and in the terminal UI's cells;
2. a pair that fails the contrast rule falls back to a readable foreground (white or black), an
   icon colour below 3:1 on the banner to the text's colour;
3. exporting a theme with the slots writes the three keys and importing the export gives them back;
4. every shipped preset's banner is the list selection's colours as before (VS Code's presets leave
   the slots default, IDEiL's two themes link them to the list selection) and its text stays
   readable (6.1 to 12.0 : 1);
5. the designer lists both slots on the Workbench page and the Check page counts the banner's
   pair like the others.
-/

namespace LeanTests.BannerSlots

open LeanTests.Support (Check)
open LeanTests.TrustPrompt (base answered pressButton)
open Ideil.Core Ideil.Term Ideil.UI

/-- An explicit colour's 8-bit value. -/
private def rgb? : Color → Option Ideil.Core.Color.Rgb
  | .rgb r g b => some ⟨r, g, b⟩
  | _ => none

/-- The contrast of two explicit colours (`0` when either is not one). -/
private def ratio (a b : Color) : Float :=
  match rgb? a, rgb? b with
  | some x, some y => Ideil.Core.Color.contrast x y
  | _, _ => 0

/-- A theme file with the banner's three keys set to `bg`, `fg` and `icon`. -/
private def themeText (bg fg icon : String) : String :=
  "{ \"name\": \"Banner test\", \"type\": \"dark\", \"colors\": { " ++
  "\"editor.background\": \"#1E1E1E\", \"editor.foreground\": \"#D4D4D4\", " ++
  s!"\"banner.background\": \"{bg}\", \"banner.foreground\": \"{fg}\", " ++
  s!"\"banner.iconForeground\": \"{icon}\" " ++ "}, \"tokenColors\": [] }"

/-- The imported theme of a text. -/
private def imported (t : String) : Option ThemeSpec :=
  match Ideil.Project.ThemeImport.ofTexts t #[] "t.json" with
  | .ok (sp, _, _) => some sp
  | .error _ => none

/-- A restricted folder's pixel scene with banner, in theme `sp`. -/
private def sceneWith (sp : ThemeSpec) : State :=
  let s0 := PixelHitPath.scene 1280 800 #["/w/proj/A.lean"]
  let s0 := { s0 with tree := FileTree.ofRoot "/w/proj" "/", trust := { enabled := true } }
  let (s, _) := answered (PixelHitPath.settle (LeanTests.Support.evs s0 [.focus false]).1)
  let (s, _) := pressButton s "Stay restricted"
  PixelHitPath.settle (s.setTheme sp)

/-- Whether ops `ops` fill a rectangle in `c`. -/
private def hasRect (ops : Array ChromeOp) (c : Color) : Bool :=
  ops.any fun | .rect _ _ _ _ k .. => k == c | _ => false

/-- Whether ops `ops` draw the banner notice in `c`. -/
private def hasNotice (ops : Array ChromeOp) (c : Color) : Bool :=
  ops.any fun | .text _ _ t _ k .. => k == c && t.startsWith "Restricted" | _ => false

/-- Whether ops `ops` draw the shield icon in `c`. -/
private def hasShield (ops : Array ChromeOp) (c : Color) : Bool :=
  ops.any fun | .icon cp _ _ _ k .. => cp == PxTrust.cpShield && k == c | _ => false

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. an imported theme's keys
  let some sp := imported (themeText "#0B3D6B" "#F2F2F2" "#FFD866")
    | check "banner: import" false ""
  check "banner: the importer reads the three keys into the two slots"
    ((sp.get .banner).bg == .rgb 0x0B 0x3D 0x6B && (sp.get .banner).fg == .rgb 0xF2 0xF2 0xF2 &&
      (sp.get .bannerIcon).fg == .rgb 0xFF 0xD8 0x66) s!"{repr (sp.get .banner)}"
  let ops := PxTrust.ops (sceneWith sp)
  check "banner: the pixel banner draws its band, notice and shield in the imported keys"
    (hasRect ops (.rgb 0x0B 0x3D 0x6B) && hasNotice ops (.rgb 0xF2 0xF2 0xF2) &&
      hasShield ops (.rgb 0xFF 0xD8 0x66)) s!"{ops.size} ops"
  let th := Theme.ofSpec sp {}
  let st := Banner.style th
  check "banner: the terminal banner takes the slot's colours"
    (st.bg == .rgb 0x0B 0x3D 0x6B && st.fg == .rgb 0xF2 0xF2 0xF2) s!"{repr st}"
  -- 2. an unreadable pair falls back
  let some bad := imported (themeText "#0B3D6B" "#1F5C8F" "#0C3E6C")
    | check "banner: import (unreadable)" false ""
  let (bg, fg) := PxTrust.colors (Theme.ofSpec bad {})
  check "banner: an unreadable pair falls back to a readable foreground on the same background"
    (bg == .rgb 0x0B 0x3D 0x6B && ratio fg bg ≥ 4.5) s!"{repr fg} on {repr bg}"
  let opsBad := PxTrust.ops (sceneWith bad)
  check "banner: the pixel banner draws the fallback text and an icon below 3:1 in the text colour"
    (hasNotice opsBad fg && hasShield opsBad fg) s!"{opsBad.size} ops"
  -- 3. export
  let text := Ideil.Project.ThemeImport.exportText sp
  check "banner: the export writes banner.background, banner.foreground and banner.iconForeground"
    ((text.splitOn "\"banner.background\": \"#0B3D6B\"").length == 2 &&
      (text.splitOn "\"banner.foreground\": \"#F2F2F2\"").length == 2 &&
      (text.splitOn "\"banner.iconForeground\": \"#FFD866\"").length == 2) ""
  match imported text with
  | some back =>
    check "banner: the export imports back to the same slots"
      (back.get .banner == sp.get .banner && back.get .bannerIcon == sp.get .bannerIcon) ""
  | none => check "banner: the export imports back" false ""
  -- 4. every preset
  let mut lo := 99.0
  let mut hi := 0.0
  for p in ThemeSpec.presets do
    let th := Theme.ofSpec p {}
    let (bg, fg) := PxTrust.colors th
    let r := ratio fg bg
    lo := min lo r
    hi := max hi r
    let own := p.name.startsWith "IDEiL"
    check s!"banner: {p.name} {if own then "links the banner slots to the list selection" else
        "leaves the banner slots default"} and reads at 4.5:1 or more"
      ((if own then (p.get .banner).bg == (p.get .listActiveSel).bg &&
          (p.get .banner).fg == (p.get .listActiveSel).fg
        else (p.get .banner).bg == .default && (p.get .bannerIcon).fg == .default) && r ≥ 4.5)
      s!"{r}"
    let (lbg, lfg) := (th.bgOr .listActiveSel bg, th.fgOr .listActiveSel fg)
    check s!"banner: {p.name}'s banner is the list selection's pair or its readable fallback"
      (bg == lbg && (fg == lfg || ratio lfg lbg < 4.5)) ""
  check "banner: the presets' banner contrast stays within 6.1 to 12.0 : 1"
    (lo ≥ 6.1 && hi ≤ 12.04) s!"{lo} to {hi}"
  -- 5. the designer and the Check page
  check "banner: the designer lists both slots on the Workbench page"
    ((ThemeSlot.onTab .workbench).contains .banner &&
      (ThemeSlot.onTab .workbench).contains .bannerIcon &&
      ThemeSlot.banner.key == "chrome.banner" && ThemeSlot.bannerIcon.key == "chrome.bannerIcon")
    ""
  let pairs := (ThemeRules.declaredPairs sp).filter (·.fg == .banner)
  check "banner: the Check page measures the banner's pair"
    (pairs.size == 1 && pairs.all fun p => p.surface == .banner && p.target == 4.5)
    s!"{pairs.size}"

end LeanTests.BannerSlots
