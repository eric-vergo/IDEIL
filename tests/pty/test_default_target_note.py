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
* **A default target that builds other targets, or whose modules are in another folder**: a
  default library with `needs` (in a `lakefile.lean` and in a `lakefile.toml`), and a default
  library with a `srcDir` in a `lakefile.toml`. Lake builds `Other` with the default target, or
  IDEiL cannot tell where the modules are: no statement about the default target.
* **A lakefile that hides a default target from a reader of text**: the string of `panic!"{"`
  before a second default library, and the attribute written `«default_target»`. The message
  for a module of the second library is not "outside the default target".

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

    def message(self, lakefile, name, toml=False):
        """The app's "imports not built" text for the file `name` of the project with `lakefile`
        (a `lakefile.toml` when `toml`)."""
        # nothing of an earlier lakefile of this folder is left: the file, and what Lake kept of it
        for old in ("lakefile.lean", "lakefile.toml", "lake-manifest.json"):
            if os.path.exists(os.path.join(self.ws, old)):
                os.remove(os.path.join(self.ws, old))
        shutil.rmtree(os.path.join(self.ws, ".lake"), ignore_errors=True)
        with open(os.path.join(self.ws, "lakefile.toml" if toml else "lakefile.lean"), "w") as f:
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

    def no_statement(self, lakefile, toml=False):
        """The message for `G.lean` (it imports `Other`) gives the command and no statement about
        the default target."""
        text = self.message(lakefile, "G.lean", toml)
        self.assertIn("imports not built: Other; run lake build Other", text)
        self.assertNotIn("outside the default target", text)

    def test_no_statement_when_a_default_library_needs_another_target(self):
        """`needs` on a default library, in both forms of the lakefile: Lake builds `Other` with
        the default target."""
        head = "import Lake\nopen Lake DSL\npackage demo\nlean_lib Other\n"
        self.no_statement(head + "@[default_target]\nlean_lib First where\n  needs := #[Other]\n")
        self.no_statement('name = "demo"\ndefaultTargets = ["First"]\n[[lean_lib]]\nname = "Other"\n'
                          '[[lean_lib]]\nname = "First"\nneeds = ["Other"]\n', toml=True)

    def test_no_statement_when_a_default_library_has_a_source_folder(self):
        """`srcDir` on a default library of a `lakefile.toml`, alone and beside another default
        library."""
        lib = '[[lean_lib]]\nname = "Other"\n[[lean_lib]]\nname = "First"\n'
        self.no_statement('name = "demo"\ndefaultTargets = ["First"]\n' + lib + 'srcDir = "src"\n',
                          toml=True)
        self.no_statement('name = "demo"\ndefaultTargets = ["First", "Second"]\n' + lib
                          + 'srcDir = "src"\n[[lean_lib]]\nname = "Second"\n', toml=True)

    def test_a_hidden_default_target_is_not_called_outside(self):
        """A second default library after `panic!"{"`, and one marked `«default_target»`: the
        message for its module does not say "outside the default target"."""
        head = "import Lake\nopen Lake DSL\npackage demo\n@[default_target]\nlean_lib First\n"
        self.no_statement(head + 'def f : String := panic!"{"\n@[default_target]\n'
                          'lean_lib Other\ndef g := "}"\n')
        text = self.message(head + "@[«default_target»]\nlean_lib Other\n", "G.lean")
        self.assertIn("imports not built: Other; run build (F7)", text)


if __name__ == "__main__":
    unittest.main()
