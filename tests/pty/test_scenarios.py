"""Runs every tests/scenarios/*.txt step file as its own test case.
Run one: python3 -m unittest tests/pty/test_scenarios.py -k 03_big5k"""

import glob
import os
import shutil
import signal
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import SCENARIOS, Scenario  # noqa: E402

TEST_TIMEOUT = 90


class _Timeout(Exception):
    pass


def _alarm(_sig, _frame):
    raise _Timeout("scenario exceeded %d s" % TEST_TIMEOUT)


class ScenarioTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="ideil-scn-")
        signal.signal(signal.SIGALRM, _alarm)
        signal.alarm(TEST_TIMEOUT)

    def tearDown(self):
        signal.alarm(0)
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_file(self, path):
        s = Scenario(path, self.tmp)
        try:
            s.run()
        finally:
            s.close()


def _make(path):
    def test(self):
        self.run_file(path)
    test.__doc__ = "scenario %s" % os.path.basename(path)
    return test


_files = sorted(glob.glob(os.path.join(SCENARIOS, "*.txt")))
for _p in _files:
    _name = "test_" + os.path.splitext(os.path.basename(_p))[0].replace("-", "_").replace(".", "_")
    setattr(ScenarioTest, _name, _make(_p))


class ScenarioInventory(unittest.TestCase):
    def test_scenarios_present(self):
        self.assertGreaterEqual(len(_files), 8, "expected at least 8 scenario files")


if __name__ == "__main__":
    unittest.main()
