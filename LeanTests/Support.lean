/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Mouse
import LeanTests.Support.Fixtures
import LeanTests.Support.TempDir
import LeanTests.Support.Timing

/-!
# Test support library

The shared test support library. `open LeanTests.Support` for `Check`, the counter, the event
helpers, the GUI fixture, the temp dirs and the CPU timer; `open LeanTests.Support.Mouse` too for `mouse` /
`press` / `release` / `click` on cells.
-/
