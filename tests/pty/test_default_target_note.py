# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""What the "imports not built" message says about the default target, for a `lakefile.lean`
whose text has a bracket in a string literal.

IDEiL reads a project's lakefile for what a plain `lake build` builds and never runs it
(`Ideil.Project.DefaultTarget`). The project here has two default libraries, `First` and `Second`,
and between their declarations a definition with the string `"["`. Nothing is built.

* **A module of the second default target**: `F.lean` imports `Second.X`. The message names the
  module and Build (F7). It must not say that the module is outside the default target, which is
  false: `lake build` builds it.
* **A module of no default target**: `G.lean` imports `Other`. All the default targets of the file
  are read, so the message says that `Other` is outside the default target, with the command.
* **A default target that IDEiL cannot follow** (a `target` declaration): the message for `Other`
  gives the command and makes no statement about the default target; the message for `Second.X`
  stays Build (F7).

Each test starts the real `ideil` under the pty harness with the supervised engine, which asks the
toolchain's Lake about the file (`lake setup-file`, which builds nothing here). Python because the
tests drive the app from outside as a black box through a pseudo-terminal (harness_py.py); Lean has
no pty test stack here.
"""

import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness_py import App  # noqa: E402

TOOLCHAIN = "leanprover/lean4:v4.36.0\n"
LAKEFILE = """import Lake
open Lake DSL
package demo
@[default_target]
lean_lib First
/-- Splits at the first `[` of a line. -/
def cut (s : String) : String := (s.splitOn "[").headD ""
@[default_target]
lean_lib Second where
  globs := #[.andSubmodules `Second]
lean_lib Other
"""
CUSTOM = """@[default_target]
target extra pkg : Unit := do
  return .pure ()
"""


class DefaultTargetNoteTest(unittest.TestCase):
    """The message of a file whose import is not built, by where the import is declared."""

    def setUp(self):
        """A scratch project under `/tmp`, not built; no app yet."""
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="ideil-default-target-", dir="/tmp"))
        self.ws = os.path.join(self.tmp, "ws")
        self.app = None
        for rel, text in (("lean-toolchain", TOOLCHAIN), ("First.lean", "def first := 1\n"),
                          ("Second.lean", "import Second.X\n"), ("Second/X.lean", "def x := 1\n"),
                          ("Other.lean", "def other := 1\n"),
                          ("F.lean", "import Second.X\n\ndef f := x\n"),
                          ("G.lean", "import Other\n\ndef g := other\n")):
            path = os.path.join(self.ws, rel)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w") as f:
                f.write(text)

    def tearDown(self):
        """Close the app and remove the folder."""
        if self.app is not None:
            self.app.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def message(self, lakefile, name):
        """The app's "imports not built" text for the file `name` of the project with `lakefile`."""
        with open(os.path.join(self.ws, "lakefile.lean"), "w") as f:
            f.write(lakefile)
        self.app = App([os.path.join(self.ws, name)], cols=150, rows=30,
                       env={"IDEIL_ENGINE": "supervised"})
        self.app.wait_for(r"imports not built: [A-Za-z.]+", timeout=180)
        text = self.app.text()
        self.app.close()
        self.app = None
        return text

    def test_a_module_of_the_second_default_target_is_built_by_f7(self):
        """`Second.X`, a module of a default target declared after a `"["`: Build (F7)."""
        text = self.message(LAKEFILE, "F.lean")
        self.assertIn("imports not built: Second.X; run build (F7)", text)
        self.assertNotIn("outside the default target", text)

    def test_a_module_of_no_default_target_is_outside_it(self):
        """`Other`, a module of a library that is no default target, with every default target
        read: outside the default target, with the command."""
        text = self.message(LAKEFILE, "G.lean")
        self.assertIn("imports not built: Other is outside the default target; "
                      "run lake build Other", text)

    def test_no_statement_when_a_default_target_cannot_be_followed(self):
        """With a default `target` in the lakefile: the command for `Other`, no statement about
        the default target; Build (F7) for `Second.X`."""
        text = self.message(LAKEFILE + CUSTOM, "G.lean")
        self.assertIn("imports not built: Other; run lake build Other", text)
        self.assertNotIn("outside the default target", text)
        text = self.message(LAKEFILE + CUSTOM, "F.lean")
        self.assertIn("imports not built: Second.X; run build (F7)", text)


if __name__ == "__main__":
    unittest.main()
