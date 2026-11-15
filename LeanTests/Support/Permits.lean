/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.Permit

/-!
# Permits for tests

The permits a test passes to the starts of a folder's code.
-/

namespace LeanTests.Support

/-- The permit of a test for `e`: a test names its own fixture, as the engine program's command
line does, so no trust decision is asked. A test of the trust behaviour itself does not use it. -/
def permit (e : Ideil.Rt.Permit.For) : IO (Ideil.Rt.Permit e) :=
  Ideil.Rt.Permit.ofInvocation e "a test"

end LeanTests.Support
