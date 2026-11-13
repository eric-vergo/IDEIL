/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemePalette

/-!
# The GUI's palette from the theme

The raylib backend's 20 palette words (`legacy`, `ansiSlots`, `word`, `ofTheme`, `hexOf`) are
defined in the UI core, `Ideil.UI.ThemePalette`, so the theme designer can resolve a frame's
colours as the backend draws them; this module re-exports them under the GUI shell's names
(`IdeilGui.Palette.word` and so on).
-/

namespace IdeilGui.Palette

export Ideil.UI.ThemePalette (legacy ansiSlots word ofTheme hexOf)

end IdeilGui.Palette
