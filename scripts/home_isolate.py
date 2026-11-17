# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The Python side of scripts/home-isolate.sh: point HOME at a per-run scratch directory.

    sys.path.insert(0, "<checkout>/scripts"); import home_isolate; home_isolate.isolate()

Test modules that start IDEiL or a test executable call `isolate()` before they start anything:
HOME and CFFIXED_USER_HOME become a fresh /tmp/ideil-home.<random> (unless the caller already
runs under one: IDEIL_REAL_HOME set and HOME different from it), ELAN_HOME, PYTHONUSERBASE and
PLAYWRIGHT_BROWSERS_PATH keep naming the real ones, and IDEIL_REAL_HOME keeps the real home for
tools that read it. Children inherit the environment, so even a product bug cannot write the real
~/.config/ideil (docs/decisions/WP6-F6-home-isolation.md). `isolate()` also switches the Library's
downloads off unless the caller names a folder (`IDEIL_LIBRARY`), keeps the status bar shown in the
test build unless the caller says (`IDEIL_STATUS_BAR=on`), names the suites' workspace trust (`trust()`, docs/decisions/WP7-TR8-suite-trust.md) and pins the toolchain the
suite runs under (`pin_toolchain()`, the twin of scripts/env.sh, docs/decisions/WP7-TR5-suite-toolchain.md):
the one this checkout's lean-toolchain names, its bin first on PATH, never elan's default.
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
        env.setdefault("IDEIL_LIBRARY", "off")  # the Library's downloads, as home-isolate.sh
        env.setdefault("IDEIL_STATUS_BAR", "on")  # the suites' status bar, as home-isolate.sh
        pin_toolchain()
        trust(env["HOME"])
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
    env.setdefault("IDEIL_LIBRARY", "off")  # the Library's downloads, as home-isolate.sh
    env.setdefault("IDEIL_STATUS_BAR", "on")  # the suites' status bar, as home-isolate.sh
    pin_toolchain()
    trust(scratch)
    return scratch


CHECKOUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def toolchain_name():
    """The toolchain this checkout's lean-toolchain names (`leanprover/lean4:v4.35.0`)."""
    with open(os.path.join(CHECKOUT, "lean-toolchain"), encoding="utf-8") as f:
        return f.read().strip()


def toolchain_dir(name=None):
    """The folder of toolchain `name` (default: `toolchain_name()`; the short `v4.34.1` form too) in
    elan's toolchains under ELAN_HOME (else ~/.elan), or None when it is not installed there: a test of
    a fixture on another toolchain then skips and names it (the twin of `ideil_toolchain_dir`); without
    ELAN_HOME, the real home's .elan (IDEIL_REAL_HOME, else the home)."""
    t = name or toolchain_name()
    if ":" not in t:
        t = "leanprover/lean4:" + t
    home = os.environ.get("ELAN_HOME") or os.path.join(
        os.environ.get("IDEIL_REAL_HOME") or os.path.expanduser("~"), ".elan")
    d = os.path.join(home, "toolchains", t.replace("/", "--").replace(":", "---"))
    return d if os.access(os.path.join(d, "bin", "lean"), os.X_OK) else None


def drop_elan_bins(path, elan_home):
    """`path` (a list of folders) without `elan_home`/bin and any folder that holds an `elan`: elan's
    proxies, wherever they are (the twin of `ideil_drop_elan_bins` in scripts/env.sh)."""
    own = os.path.join(elan_home, "bin")
    return [p for p in path if p and p != own and not os.access(os.path.join(p, "elan"), os.X_OK)]


def pin_toolchain():
    """On macOS, put the bin of the checkout's toolchain first on PATH (elan's proxies after it) and
    export IDEIL_SUITE_TOOLCHAIN and IDEIL_SUITE_TOOLCHAIN_DIR, as scripts/env.sh does; elan is never
    asked, so neither its default nor a folder's lean-toolchain picks a suite's `lean` or `lake`.
    ELAN_HOME defaults to the real home's .elan (IDEIL_REAL_HOME, else the home). Returns the
    toolchain's folder. When it is not installed it fails closed, as env.sh does: elan's proxies are
    taken off PATH (so nothing is downloaded) and RuntimeError says so."""
    env = os.environ
    if sys.platform != "darwin":
        return env.get("IDEIL_TOOLCHAIN")
    env.setdefault("ELAN_HOME", os.path.join(env.get("IDEIL_REAL_HOME") or os.path.expanduser("~"), ".elan"))
    path = env.get("PATH", "").split(os.pathsep)
    elan_bin = os.path.join(env["ELAN_HOME"], "bin")
    if elan_bin not in path:
        path.insert(0, elan_bin)
    env["IDEIL_SUITE_TOOLCHAIN"] = toolchain_name()
    d = toolchain_dir()
    if d is None:
        env.pop("IDEIL_SUITE_TOOLCHAIN_DIR", None)
        env["PATH"] = os.pathsep.join(drop_elan_bins(path, env["ELAN_HOME"]))
        raise RuntimeError(f"home_isolate: {env['IDEIL_SUITE_TOOLCHAIN']} is not installed in "
                           f"{env['ELAN_HOME']}/toolchains; elan's proxies are off PATH, so nothing is "
                           f"downloaded (install it: elan toolchain install {env['IDEIL_SUITE_TOOLCHAIN']})")
    env["IDEIL_SUITE_TOOLCHAIN_DIR"] = d
    if path[0] != os.path.join(d, "bin"):
        path.insert(0, os.path.join(d, "bin"))
    env["PATH"] = os.pathsep.join(path)
    return d


def trust(home):
    """Unless IDEIL_TRUST names one already (a test of trust itself names an empty file), point it at
    a file in the scratch `home` that trusts the fixture roots: /tmp, $TMPDIR and this checkout, each
    by its real path (the twin of the trust block in home-isolate.sh); returns the file in use."""
    env = os.environ
    if env.get("IDEIL_TRUST"):
        return env["IDEIL_TRUST"]
    roots = ["/tmp", env.get("TMPDIR") or "", CHECKOUT]
    lines = [os.path.realpath(r) for r in roots if r and os.path.isdir(r)]
    path = os.path.join(home, ".ideil-suite-trust")
    with open(path, "w", encoding="utf-8") as f:
        f.write("".join(dict.fromkeys(l + "\n" for l in lines)))
    env["IDEIL_TRUST"] = path
    return path
