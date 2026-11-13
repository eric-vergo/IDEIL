/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.PxInfoBody
import Ideil.UI.PxGutter

/-!
# The theme designer's preview on the pixel layer

The designer's preview is a built-in scene drawn by the app's own code; in the GUI it shows the
scene's cells (the terminal's rendition of it), with the probe line and the reach as cells
(`ThemeEditor/Preview.lean`). This painter adds nothing over them: the preview's pixel layer (the
probe line, the hover and selection outlines) is not drawn yet.
-/

namespace Ideil.UI.PxThemeSample

open Ideil.Term

/-- The painter of the designer's preview on the pixel layer in points: nothing yet (the preview is
its cells). -/
def ops (_s : State) (_l : Layout := layout _s) : Array ChromeOp := #[]

end Ideil.UI.PxThemeSample
