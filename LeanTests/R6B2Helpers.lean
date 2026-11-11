import Ideil.UI.App
import Ideil.Core.Hex
import Ideil.Core.KeyValue
import Ideil.Core.Num
import IdeilGui.Stub
import IdeilGui.Palette

/-! Round 6 B2: the shared helpers (`Ideil/Core/Hex`, …) and, for every cluster merged into one
home, the edge cases where the old copies differed or could have differed — pinned through the
callers' public functions before the merge, so a later change that alters a caller's output
fails here. Run: `lake exe ideil-b2-test` (until B4 folds it into a suite runner). -/

namespace R6B2Helpers

open Ideil.Core Ideil.Term Ideil.UI

abbrev Check := String → Bool → String → IO Unit

/-! ## Hex digits and colour text (B1 §1.4) -/

def hexTests (check : Check) : IO Unit := do
  -- upper case: theme files, the colour picker, the GUI palette log, percent-encoding
  check "hex: colour picker #RRGGBB upper case" (ColorPicker.hexOf (0xab, 0x0c, 0xff) == "#AB0CFF") ""
  check "hex: colour picker parses either case, with or without #"
    (ColorPicker.parseHex "aB0cFf" == some (0xab, 0x0c, 0xff) && ColorPicker.parseHex "#AB0CFF" == some (0xab, 0x0c, 0xff) &&
     ColorPicker.parseHex "#AB0CF" == none && ColorPicker.parseHex "#AB0CFG" == none) ""
  check "hex: colour picker digit test" (ColorPicker.isHexDigit 'f' && ColorPicker.isHexDigit 'F' && !ColorPicker.isHexDigit 'g') ""
  check "hex: theme colorStr upper case" (ThemeSpec.colorStr (.rgb 0xab 0x0c 0xff) == "#AB0CFF") ""
  check "hex: theme parseColor? either case"
    (ThemeSpec.parseColor? "#ab0cFF" == some (.rgb 0xab 0x0c 0xff) && ThemeSpec.parseColor? "#ab0cFG" == none) ""
  check "hex: theme hexBytes? 6 and 8 digits"
    (ThemeSpec.hexBytes? "#ab0cFF" == some #[0xab, 0x0c, 0xff] && ThemeSpec.hexBytes? "#01020304" == some #[1, 2, 3, 4] &&
     ThemeSpec.hexBytes? "#0102030" == none && ThemeSpec.hexBytes? "ab0cff" == none) ""
  check "hex: palette log #RRGGBB upper case" (IdeilGui.Palette.hexOf 0xAB0CFF80 == "#AB0CFF") ""
  check "hex: percent-encoding upper case" (Ideil.Project.Serve.encodeSegment "a b/é" == "a%20b%2F%C3%A9") ""
  -- lower case, zero-padded: cache keys and the stub log (compared byte-wise, name files)
  check "hex: MathImg.hex16 lower case, 16 digits" (MathImg.hex16 0xAB == "00000000000000ab") ""
  check "hex: BlueprintCache.hex lower case, 16 digits"
    (Ideil.Project.BlueprintCache.hex 0xFEDCBA9876543210 == "fedcba9876543210" &&
     Ideil.Project.BlueprintCache.hex 0 == "0000000000000000") ""
  check "hex: stub hex8 lower case, 8 digits" (IdeilGui.Stub.hex8 0xAB0CFF == "00ab0cff") ""
  -- parsers
  check "hex: Markdown &#x entities either case"
    (Markdown.decodeEntities "&#x41;&#X61;&#xe9;" == "Aaé" && Markdown.decodeEntities "&#xZ1;" == "&#xZ1;") ""
  check "hex: percent-decoding either case"
    (Ideil.Project.Serve.percentDecode "%41%c3%A9" == some "Aé" && Ideil.Project.Serve.percentDecode "%4" == none &&
     Ideil.Project.Serve.percentDecode "%zz" == none) ""
  let rx (src line : String) : Array (Nat × Nat) :=
    match Regex.compile src true with | .ok r => r.findAll line | .error _ => #[]
  check "hex: regex \\x and \\u escapes either case"
    (rx "\\x41\\x6a" "zAj" == #[(1, 3)] && rx "\\u00E9" "é" == #[(0, 1)] && rx "\\u{1F600}" "😀" == #[(0, 1)]) ""
  -- the shared module itself
  check "hex: Core.Hex.hexVal? digits and letters"
    ((("09afAFgG/:@`".toList).map Hex.hexVal?) ==
      [some 0, some 9, some 10, some 15, some 10, some 15, none, none, none, none, none, none]) ""
  check "hex: Core.Hex.hexByteUpper takes the byte modulo 256"
    (Hex.hexByteUpper 0 == "00" && Hex.hexByteUpper 255 == "FF" && Hex.hexByteUpper 0x1A0 == "A0") ""
  check "hex: Core.Hex.hexLower pads, never cuts"
    (Hex.hexLower 0xab 4 == "00ab" && Hex.hexLower 0xabc 2 == "abc" && Hex.hexLower 0 0 == "0") ""
  check "hex: Core.Hex.rgbHexUpper" (Hex.rgbHexUpper 1 0xab 255 == "#01ABFF") ""

/-! ## `key = value` files and clamping (B1 §1.5, §1.17) -/

def kvTests (check : Check) : IO Unit := do
  -- UIConfig refuses a value with `=`; the session and theme files split at the first `=`
  let c := UIConfig.ofText "sidebarWidth = 33 = 4\ninfoWidth=41\n"
  check "kv: UIConfig ignores a line with two =" (c.sidebarWidth == ({} : UIConfig).sidebarWidth && c.infoWidth == 41) s!"{c.sidebarWidth}"
  let ss := Session.ofText "version = 1\nroot = /a=b\ntab = /a=b/x.lean\t3\t4\t5\n"
  check "kv: session keeps = in values" ((ss.map (·.root)) == some "/a=b" && (ss.map (·.tabs.size)) == some 1 &&
    (ss.bind (·.tabs[0]?.map (·.path))) == some "/a=b/x.lean") ""
  let th := ThemeSpec.ofText "name = a = b\n"
  check "kv: theme keeps = in the name" (th.name == "a = b") th.name
  -- the BOM, comments, booleans
  let c2 := UIConfig.ofText "\uFEFFsidebar = true\n# chrome = off\ninfoview = 0\nchrome = maybe\n"
  check "kv: UIConfig BOM, comment, true/0, bad bool" (c2.sidebar == some true && c2.infoview == some false && c2.chrome == none) ""
  let ss2 := Session.ofText "\uFEFFversion = 1\nroot = /r\npanelVisible = 1\nsidebar = off\n"
  check "kv: session BOM and booleans" ((ss2.map (·.panelVisible)) == some true && (ss2.bind (·.sidebar)) == some false) ""
  check "kv: on/off written" ((UIConfig.toText { sidebar := some true, infoview := some false }).splitOn "\n" |>.any (· == "infoview = off")) ""
  -- clamping the panes read from the file
  let cl := UIConfig.clamp { sidebarWidth := 5, infoWidth := 1000, panelRows := some 0 }
  check "num: UIConfig.clamp to the ranges" (cl.sidebarWidth == UIConfig.sidebarRange.1 && cl.infoWidth == UIConfig.infoRange.2 &&
    cl.panelRows == some UIConfig.panelRange.1) s!"{cl.sidebarWidth} {cl.infoWidth} {cl.panelRows}"
  -- the shared modules
  check "kv: splitKV? first = or exactly one"
    (KeyValue.splitKV? " a = b = c " == some ("a", "b = c") && KeyValue.splitKV? "a=b=c" (eqInValue := false) == none &&
     KeyValue.splitKV? "a = b" (eqInValue := false) == some ("a", "b") && KeyValue.splitKV? "ab" == none &&
     KeyValue.splitKV? "=" == some ("", "")) ""
  check "kv: render/lines" (KeyValue.render #["a", "b"] == "a\nb\n" && KeyValue.lines "a\nb\n" == #["a", "b", ""]) ""
  check "num: clampTo, also on an empty range" (clampTo (2, 5) 1 == 2 && clampTo (2, 5) 9 == 5 && clampTo (2, 5) 3 == 3 &&
    clampTo (5, 2) 3 == 5) ""

end R6B2Helpers

open R6B2Helpers in
def main : IO UInt32 := do
  let passed ← IO.mkRef 0
  let failed ← IO.mkRef 0
  let check : Check := fun name ok detail => do
    if ok then passed.modify (· + 1)
    else
      failed.modify (· + 1)
      IO.eprintln s!"FAIL: {name}{if detail.isEmpty then "" else ": " ++ detail}"
  hexTests check
  kvTests check
  IO.println s!"b2 helpers: {← passed.get} passed, {← failed.get} failed"
  return if (← failed.get) == 0 then 0 else 1
