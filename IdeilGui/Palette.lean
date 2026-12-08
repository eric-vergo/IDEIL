/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemePalette

/-!
# The GUI's palette from the theme

The 20 palette words of the native backend (`legacy`, `ansiSlots`, `word`, `ofTheme`, `hexOf`) are
defined in the UI core, `Ideil.UI.ThemePalette`. Thus the theme designer can resolve the colors of
a frame as the backend draws them. This module exports them again under the names of the GUI shell
(`IdeilGui.Palette.word` and the others).
-/

namespace IdeilGui.Palette

export Ideil.UI.ThemePalette (legacy ansiSlots word ofTheme hexOf)

end IdeilGui.Palette
