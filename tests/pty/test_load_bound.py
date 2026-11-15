# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The verdict of a wall-time check in the terminal suite (`harness_py.load_bound`): a pass passes,
a failure on a busy machine is skipped as not comparable, a failure on a quiet one fails."""

import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness_py  # noqa: E402


class LoadBoundTest(unittest.TestCase):
    """`load_bound` and `timing_max_load` on chosen load limits."""

    def setUp(self):
        """Keep the caller's load limit."""
        self.saved = os.environ.get("IDEIL_TIMING_MAX_LOAD")

    def tearDown(self):
        """Restore the caller's load limit."""
        if self.saved is None:
            os.environ.pop("IDEIL_TIMING_MAX_LOAD", None)
        else:
            os.environ["IDEIL_TIMING_MAX_LOAD"] = self.saved

    def test_pass(self):
        """A check that held passes."""
        harness_py.load_bound(self, True, "never shown")

    def test_busy_machine_is_not_comparable(self):
        """A failure above the load limit is a skip, not a failure."""
        os.environ["IDEIL_TIMING_MAX_LOAD"] = "-1"
        with self.assertRaises(unittest.SkipTest):
            harness_py.load_bound(self, False, "slow")

    def test_quiet_machine_fails(self):
        """A failure at or below the load limit fails."""
        os.environ["IDEIL_TIMING_MAX_LOAD"] = "1000000"
        with self.assertRaises(AssertionError):
            harness_py.load_bound(self, False, "slow")

    def test_default_limit_is_the_core_count(self):
        """Without IDEIL_TIMING_MAX_LOAD the limit is the core count."""
        os.environ.pop("IDEIL_TIMING_MAX_LOAD", None)
        self.assertEqual(harness_py.timing_max_load(), float(os.cpu_count() or 1))


if __name__ == "__main__":
    unittest.main()
