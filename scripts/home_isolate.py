# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The Python side of scripts/home-isolate.sh: point HOME at a per-run scratch directory.

    sys.path.insert(0, "<checkout>/scripts"); import home_isolate; home_isolate.isolate()

Test modules that start IDEiL or a test executable call `isolate()` before they start anything:
HOME and CFFIXED_USER_HOME become a fresh /tmp/ideil-home.<random> (unless the caller already
runs under one: IDEIL_REAL_HOME set and HOME different from it), ELAN_HOME, PYTHONUSERBASE and
PLAYWRIGHT_BROWSERS_PATH keep naming the real ones, and IDEIL_REAL_HOME keeps the real home for
tools that read it. Children inherit the environment, so even a product bug cannot write the real
~/.config/ideil (docs/design/testing.md). `isolate()` also switches the Library's
downloads off unless the caller names a folder (`IDEIL_LIBRARY`), keeps the status bar shown in the
test build unless the caller says (`IDEIL_STATUS_BAR=on`), names the suites' workspace trust (`trust()`, docs/design/testing.md) and pins the toolchain the
suite runs under (`pin_toolchain()`, the twin of scripts/env.sh, docs/design/testing.md):
the one this checkout's lean-toolchain names, its bin first on PATH, never elan's default.
The home records its holder (`<pid> <start time>` in `.ideil-home-holder`, as home-isolate.sh writes it) and is
removed when that process exits.

    python3 -I scripts/home_isolate.py alive FILE        exit 0 when FILE's holder still runs
    python3 -I scripts/home_isolate.py sweep [--root DIR] [--dry-run]
    python3 -I scripts/home_isolate.py selftest

`sweep` removes the scratch homes (`ideil-home.*`, this user's) under DIR (default /tmp) whose holder is gone:
its pid is not running, or runs with another start time (the pid was reused). A home with no holder record (made
by an older checkout's run, which may still be going) is never removed; each is named. `selftest` runs the sweep
on a private root (never on the shared temporary folder), the removal at exit from bash and zsh, and the refusal
in a shell where home-isolate.sh cannot find its folder.
Exit status: a library; the commands: 0 on success, 1 otherwise, 2 on a bad argument.
Python, not Lean: the pty and QA suites are Python and must set their own process environment
before they spawn anything.
"""

import atexit
import os
import shutil
import site
import subprocess
import sys
import tempfile

HOLDER = ".ideil-home-holder"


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
    pid = os.getpid()
    with open(os.path.join(scratch, HOLDER), "w", encoding="utf-8") as f:
        f.write("%d %s\n" % (pid, start_time(pid)))
    atexit.register(remove_own, scratch, pid)
    env["HOME"] = scratch
    env["CFFIXED_USER_HOME"] = scratch
    env.setdefault("IDEIL_LIBRARY", "off")  # the Library's downloads, as home-isolate.sh
    env.setdefault("IDEIL_STATUS_BAR", "on")  # the suites' status bar, as home-isolate.sh
    pin_toolchain()
    trust(scratch)
    return scratch


CHECKOUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def toolchain_name():
    """The toolchain this checkout's lean-toolchain names (`leanprover/lean4:v4.36.0`)."""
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


def start_time(pid):
    """The start time `ps -o lstart=` prints for a running `pid` (a reused pid has another), "" when gone."""
    try:
        out = subprocess.run(["ps", "-o", "lstart=", "-p", str(pid)], capture_output=True, text=True,
                             check=False).stdout
    except OSError:
        return ""
    return out.strip()


def remove_own(home, pid):
    """At exit: remove `home` when this process is the one that made it (a forked child inherits the hook)."""
    if os.getpid() == pid:
        shutil.rmtree(home, ignore_errors=True)


def holder_alive(path):
    """True when the holder record at `path` names a pid that runs with the recorded start time; False when the
    pid is gone or reused; None when there is no readable record."""
    try:
        with open(path, encoding="utf-8") as f:
            pid, _, started = f.read().strip().partition(" ")
        pid = int(pid)
    except (OSError, ValueError):
        return None
    now = start_time(pid)
    return bool(now) and now == started.strip()


def sweep(root="/tmp", dry_run=False, out=sys.stdout):
    """Remove this user's `ideil-home.*` folders under `root` whose holder is gone; keep the others (a live holder,
    or no record). Returns (removed, kept_unknown)."""
    removed, unknown = [], []
    uid = os.getuid()
    try:
        names = sorted(os.listdir(root))
    except OSError:
        return removed, unknown
    for n in names:
        d = os.path.join(root, n)
        if not n.startswith("ideil-home.") or os.path.islink(d) or not os.path.isdir(d):
            continue
        try:
            if os.stat(d).st_uid != uid:
                continue
        except OSError:
            continue
        alive = holder_alive(os.path.join(d, HOLDER))
        if alive is None:
            unknown.append(d)
            out.write("home-isolate sweep: kept %s (no holder record)\n" % d)
        elif not alive:
            removed.append(d)
            out.write("home-isolate sweep: %s %s (its holder is gone)\n" % ("would remove" if dry_run else "removed", d))
            if not dry_run:
                shutil.rmtree(d, ignore_errors=True)
    return removed, unknown


def selftest():
    """The sweep on a private root and the sourced script's removal at exit and refusal; 0 when all hold."""
    bad = []
    root = tempfile.mkdtemp(prefix="ideil-sweep-selftest.")
    try:
        def home(name, record):
            """A planted home `name` under the private root, with the holder `record` (None: no record)."""
            d = os.path.join(root, name)
            os.mkdir(d)
            if record is not None:
                with open(os.path.join(d, HOLDER), "w", encoding="utf-8") as f:
                    f.write(record)
            return d
        me = os.getpid()
        gone = subprocess.Popen(["true"])
        gone.wait()
        live = home("ideil-home.live", "%d %s\n" % (me, start_time(me)))
        dead = home("ideil-home.dead", "%d Thu Jan  1 00:00:00 1970\n" % gone.pid)
        reused = home("ideil-home.reused", "%d Thu Jan  1 00:00:00 1970\n" % me)
        norec = home("ideil-home.norecord", None)
        other = home("other.dead", "%d x\n" % gone.pid)
        removed, unknown = sweep(root, out=open(os.devnull, "w"))
        for d, want in ((live, True), (dead, False), (reused, False), (norec, True), (other, True)):
            if os.path.isdir(d) != want:
                bad.append("%s %s, want %s" % (os.path.basename(d), "kept" if os.path.isdir(d) else "removed",
                                                "kept" if want else "removed"))
        if unknown != [norec]:
            bad.append("the home without a record is not named: %r" % unknown)
        here = os.path.dirname(os.path.abspath(__file__))
        script = os.path.join(here, "home-isolate.sh")
        for sh in (["bash"], ["zsh", "-f"]):
            if not shutil.which(sh[0]):
                continue
            env = {k: v for k, v in os.environ.items() if k not in ("IDEIL_REAL_HOME", "CFFIXED_USER_HOME", "IDEIL_TRUST")}
            env["HOME"] = os.environ.get("IDEIL_REAL_HOME") or os.environ.get("HOME", "")
            p = subprocess.run(sh + ["-c", 'source "$1" && cat "$HOME/%s" && printf "%%s\\n" "$HOME"' % HOLDER,
                                     "x", script], capture_output=True, text=True, env=env, check=False)
            lines = p.stdout.strip().splitlines()
            made = lines[-1] if lines else ""
            if p.returncode != 0 or not made.startswith("/tmp/ideil-home."):
                bad.append("%s: sourcing failed: %r %r" % (sh[0], p.stdout, p.stderr))
            elif os.path.exists(made):
                bad.append("%s: the home %s is left after the shell exited" % (sh[0], made))
                shutil.rmtree(made, ignore_errors=True)
            elif len(lines) < 2 or not lines[0].split(" ", 1)[0].isdigit():
                bad.append("%s: no holder record: %r" % (sh[0], p.stdout))
        # a copy of the script whose folder lacks env.sh: refused before HOME changes
        lone = os.path.join(root, "lone")
        os.mkdir(lone)
        shutil.copy(script, os.path.join(lone, "home-isolate.sh"))
        p = subprocess.run(["bash", "-c", 'h="$HOME"; source "$1"; r=$?; [ "$HOME" = "$h" ] && echo same; exit $r',
                            "x", os.path.join(lone, "home-isolate.sh")], capture_output=True, text=True, check=False)
        if p.returncode != 1 or "same" not in p.stdout or "nothing was changed" not in p.stderr:
            bad.append("a shell that cannot find the folder is not refused cleanly: %d %r %r"
                       % (p.returncode, p.stdout, p.stderr))
    finally:
        shutil.rmtree(root, ignore_errors=True)
    for b in bad:
        print("home-isolate selftest: FAIL %s" % b)
    print("home-isolate selftest: %s" % ("PASS" if not bad else "FAIL"))
    return 0 if not bad else 1


def main(argv):
    """The commands `alive`, `sweep` and `selftest`; returns the exit status."""
    if argv[:1] == ["alive"] and len(argv) == 2:
        return 0 if holder_alive(argv[1]) else 1
    if argv[:1] == ["sweep"]:
        root, dry, rest = "/tmp", False, argv[1:]
        while rest:
            if rest[0] == "--root" and len(rest) > 1:
                root, rest = rest[1], rest[2:]
            elif rest[0] == "--dry-run":
                dry, rest = True, rest[1:]
            else:
                print("home_isolate: unknown argument %s" % rest[0], file=sys.stderr)
                return 2
        sweep(root, dry)
        return 0
    if argv == ["selftest"]:
        return selftest()
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
