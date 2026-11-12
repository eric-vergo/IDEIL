# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The Python side of scripts/home-isolate.sh: point HOME at a per-run scratch directory.

    sys.path.insert(0, "<checkout>/scripts"); import home_isolate; home_isolate.isolate()

Test modules that start IDEiL or a test executable call `isolate()` before they start anything:
HOME and CFFIXED_USER_HOME become a fresh /tmp/ideil-home.<random> (unless the caller already
runs under one: IDEIL_REAL_HOME set and HOME different from it), ELAN_HOME, PYTHONUSERBASE and
PLAYWRIGHT_BROWSERS_PATH keep naming the real ones, and IDEIL_REAL_HOME keeps the real home for
tools that read it. Children inherit the environment, so even a product bug cannot write the real
~/.config/ideil (docs/decisions/WP6-F6-home-isolation.md).
Exit status: none (a library).
Python, not Lean: the pty and QA suites are Python and must set their own process environment
before they spawn anything.
"""

import os
import site
import sys
import tempfile


def isolate():
    """Redirect HOME for this process and its children (idempotent); returns the scratch home."""
    env = os.environ
    real = env.get("IDEIL_REAL_HOME")
    if real and env.get("HOME") and env["HOME"] != real:
        env.setdefault("CFFIXED_USER_HOME", env["HOME"])
        return env["HOME"]
    real = env.get("HOME") or os.path.expanduser("~")
    env["IDEIL_REAL_HOME"] = real
    env.setdefault("ELAN_HOME", os.path.join(real, ".elan"))
    elan_bin = os.path.join(env["ELAN_HOME"], "bin")
    if elan_bin not in env.get("PATH", "").split(os.pathsep):
        env["PATH"] = elan_bin + os.pathsep + env.get("PATH", "")
    if not env.get("PYTHONUSERBASE"):
        env["PYTHONUSERBASE"] = site.getuserbase()
    pw = os.path.join(real, "Library", "Caches", "ms-playwright")
    if sys.platform == "darwin" and not env.get("PLAYWRIGHT_BROWSERS_PATH") and os.path.isdir(pw):
        env["PLAYWRIGHT_BROWSERS_PATH"] = pw
    scratch = tempfile.mkdtemp(prefix="ideil-home.", dir="/tmp")
    env["HOME"] = scratch
    env["CFFIXED_USER_HOME"] = scratch
    return scratch
