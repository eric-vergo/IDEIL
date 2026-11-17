# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Terminal test runner that runs every tests/scenarios/*.txt step file as its own test case.

Run one: python3 -m unittest tests/pty/test_scenarios.py -k 03_big5k

The step language and the runner live in harness_py.py (class Scenario). Python because the
scenarios drive the real `ideil` binary through a pseudo-terminal from outside the process under
test, and Python's pty/pexpect/pyte/unittest stack has no Lean equivalent in this repository.
"""

import glob
import os
import shutil
import signal
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import SCENARIOS, Scenario, ScenarioError  # noqa: E402

# The whole-scenario alarm guards against a hang that no step's own wait bounds (a blocked write, a
# `run` command): TEST_TIMEOUT seconds, or three times the scenario's longest `timeout` step when that
# is more, so a scenario whose waits are long by design (an external Lean server that starts and
# elaborates) is not cut off by a loaded machine before its own steps time out.
TEST_TIMEOUT = 90


class _Timeout(Exception):
    pass


def scenario_limit(path):
    """The alarm for scenario file `path` in seconds: TEST_TIMEOUT, or three times its longest
    `timeout <seconds>` step when that is more."""
    longest = 0.0
    with open(path, encoding="utf-8") as f:
        for line in f:
            parts = line.split()
            if len(parts) == 2 and parts[0] == "timeout":
                try:
                    longest = max(longest, float(parts[1]))
                except ValueError:
                    pass
    return max(TEST_TIMEOUT, int(3 * longest))


def _alarm(_sig, _frame):
    """SIGALRM handler: abort a scenario that has run longer than its limit (`scenario_limit`)."""
    raise _Timeout("scenario exceeded its time limit")


class ScenarioTest(unittest.TestCase):
    def setUp(self):
        """Create the temporary directory the scenario's `$TMP` stands for."""
        self.tmp = tempfile.mkdtemp(prefix="ideil-scn-")
        signal.signal(signal.SIGALRM, _alarm)

    def tearDown(self):
        """Disarm the alarm and remove the temporary directory."""
        signal.alarm(0)
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_file(self, path):
        """Run the scenario file `path` under its alarm (`scenario_limit`) and close its apps
        afterwards, also when a step fails."""
        limit = scenario_limit(path)
        signal.alarm(limit)
        s = Scenario(path, self.tmp)
        try:
            s.run()
        except _Timeout:
            raise AssertionError("scenario %s exceeded its %d s limit"
                                 % (os.path.basename(path), limit)) from None
        finally:
            s.close()


# The test method that runs the scenario file `path`; its __doc__ names the file.
def _make(path):
    # Test body: run the scenario with this case's temporary directory.
    def test(self):
        self.run_file(path)
    test.__doc__ = "scenario %s" % os.path.basename(path)
    return test


_files = sorted(glob.glob(os.path.join(SCENARIOS, "*.txt")))
for _p in _files:
    _name = "test_" + os.path.splitext(os.path.basename(_p))[0].replace("-", "_").replace(".", "_")
    setattr(ScenarioTest, _name, _make(_p))


# Numbers that two older scenario files share (they were numbered before the check existed and are
# cited by those names in the history); no number may be added here, a new scenario takes a free one.
SHARED_NUMBERS = {"12": 2, "62": 2}


def duplicate_numbers(names):
    """The numeric prefixes (`112` of `112_trust_prompt.txt`) that more files carry than
    SHARED_NUMBERS allows, as a sorted list of `number: file, file` strings.
    """
    by = {}
    for n in names:
        head = n.split("_", 1)[0]
        if head.isdigit():
            by.setdefault(head, []).append(n)
    return ["%s: %s" % (k, ", ".join(sorted(v))) for k, v in sorted(by.items())
            if len(v) > SHARED_NUMBERS.get(k, 1)]


class ScenarioInventory(unittest.TestCase):
    def test_numbers_unique(self):
        """No two scenario files carry the same number (the two named in SHARED_NUMBERS excepted)."""
        dup = duplicate_numbers([os.path.basename(p) for p in _files])
        self.assertEqual(dup, [], "scenario numbers used twice: " + "; ".join(dup))

    def test_numbers_check_fails_on_a_planted_duplicate(self):
        """The check names a planted duplicate and passes the real inventory's shared pairs."""
        planted = ["05_a.txt", "112_x.txt", "112_y.txt", "12_p.txt", "12_q.txt", "12_r.txt", "z_unnumbered.txt"]
        self.assertEqual(duplicate_numbers(planted), ["112: 112_x.txt, 112_y.txt",
                                                      "12: 12_p.txt, 12_q.txt, 12_r.txt"])
        self.assertEqual(duplicate_numbers(["12_a.txt", "12_b.txt", "62_a.txt", "62_b.txt"]), [])

    def test_limit_follows_the_longest_timeout(self):
        """A scenario's alarm is TEST_TIMEOUT, or three times its longest `timeout` step: the
        external engine's outline scenario (steps of 90 s) gets 270 s, one without long waits 90 s.
        """
        self.assertEqual(scenario_limit(os.path.join(SCENARIOS, "95_outline_external.txt")), 270)
        short = [p for p in _files if "timeout" not in open(p, encoding="utf-8").read()]
        self.assertTrue(short and all(scenario_limit(p) == TEST_TIMEOUT for p in short))

    def test_sleep_takes_whole_milliseconds(self):
        """A `sleep` step takes whole milliseconds: `sleep 0.5` (seconds by mistake, a pause of half
        a millisecond) fails its step, `sleep 5` passes, and no scenario file has a fraction."""
        d = tempfile.mkdtemp(prefix="ideil-scn-sleep-")
        try:
            for text, ok in (("sleep 5\n", True), ("sleep 0.5\n", False), ("sleep 2s\n", False)):
                p = os.path.join(d, "s.txt")
                with open(p, "w", encoding="utf-8") as f:
                    f.write(text)
                s = Scenario(p, d)
                try:
                    if ok:
                        s.run()
                    else:
                        self.assertRaises(ScenarioError, s.run)
                finally:
                    s.close()
        finally:
            shutil.rmtree(d, ignore_errors=True)
        bad = [os.path.basename(p) for p in _files for ln in open(p, encoding="utf-8")
               if ln.split()[:1] == ["sleep"] and not (len(ln.split()) == 2 and ln.split()[1].isdigit())]
        self.assertEqual(bad, [], "scenarios with a sleep that is not whole milliseconds")

    def test_scenarios_present(self):
        """At least eight scenario files were found."""
        self.assertGreaterEqual(len(_files), 8, "expected at least 8 scenario files")


if __name__ == "__main__":
    unittest.main()
