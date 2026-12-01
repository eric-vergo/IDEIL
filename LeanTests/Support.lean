/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Mouse
import LeanTests.Support.Fixtures
import LeanTests.Support.Permits
import LeanTests.Support.TempDir
import LeanTests.Support.Timing
import LeanTests.Support.Units
import LeanTests.Support.Flow

/-!
# Test support library

The shared test support library. `open LeanTests.Support` for `Check`, the counter, the event
helpers, the GUI fixture, the temp dirs, the CPU timer, the timing lock and the test units
(`units% do`); `open LeanTests.Support.Mouse` too for `mouse` / `press` / `release` / `click` on
cells.
-/
