"""`#eval` display through the Lean-written IR interpreter (WP-11), embedded engine.

    python3 -m unittest tests/pty/test_interp.py -v

The embedded engine only keeps a file with `#eval` when the WP-08 guard is off, so every test
sets IDEIL_EVAL_GUARD=off IDEIL_ENGINE=embedded. The message row shows the diagnostic of the
cursor's line. E4b: `InterpUISupervised` runs the same cases under the supervised engine (the
worker gets `--interp`).
"""

import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402

COLS, ROWS = 100, 24
MSG_ROW, STATUS_ROW = ROWS - 2, ROWS - 1

SRC = """def fib : Nat → Nat
  | 0 => 0
  | 1 => 1
  | n + 2 => fib n + fib (n + 1)
#eval fib 20
#eval IO.println "io stays with Lean"
#eval (List.range 3000000).foldl (· + ·) 0
#eval s!"fib 10 = {fib 10}"
"""


class InterpUI(unittest.TestCase):
    ENGINE = "embedded"

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="ideil-interp-")
        self.apps = []

    def tearDown(self):
        for a in self.apps:
            try:
                a.dump("interp-" + self.id().split(".")[-1])
                a.close()
            except Exception:
                pass
        shutil.rmtree(self.tmp, ignore_errors=True)

    def open(self, **env):
        path = os.path.join(self.tmp, "evals.lean")
        with open(path, "w") as f:
            f.write(SRC)
        e = {"IDEIL_ENGINE": self.ENGINE, "IDEIL_EVAL_GUARD": "off", "IDEIL_DEBOUNCE_MS": "0"}
        e.update(env)
        a = App(path, COLS, ROWS, env=e)
        self.apps.append(a)
        a.wait_until(lambda x: (self.ENGINE + " ✓") in x.row(STATUS_ROW), "engine idle", timeout=60)
        return a

    def msg_at(self, a, down, needle):
        a.send_keys("<Down>" * down)
        a.wait_until(lambda x: needle in x.row(MSG_ROW), "message %r" % needle, timeout=10)
        return a.row(MSG_ROW)

    def test_interp_line(self):
        a = self.open()
        row = self.msg_at(a, 4, "interp:")
        self.assertIn("info: interp: 6765", row)
        sys.stderr.write("\n    [text dump of the #eval line]\n")
        for r in (4, MSG_ROW):
            sys.stderr.write("    |%s|\n" % a.row(r).rstrip())
        # a String result keeps Lean's `Repr` form
        row = self.msg_at(a, 3, "fib 10 = 55")
        self.assertIn('info: interp: "fib 10 = 55"', row)

    def test_unsupported_degrades_silently(self):
        a = self.open()
        # IO is not interpreted: Lean's own output, no `interp:` and no error
        row = self.msg_at(a, 5, "io stays with Lean")
        self.assertNotIn("interp:", row)
        # out of interpreter fuel (3e6 steps > the 2e6 budget): Lean's own output only
        row = self.msg_at(a, 1, "4499998500000")
        self.assertNotIn("interp:", row)
        self.assertNotIn("error", a.row(MSG_ROW))

    def test_interp_off(self):
        a = self.open(IDEIL_INTERP="off")
        row = self.msg_at(a, 4, "6765")
        self.assertNotIn("interp:", row)


class InterpUISupervised(InterpUI):
    ENGINE = "supervised"


if __name__ == "__main__":
    unittest.main()
