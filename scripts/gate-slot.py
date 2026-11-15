#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Machine-wide gate places, so that heavy gates on a shared machine do not time each other out.

At most LIMIT (two) heavy runs (a whole suite, `scripts/qa.sh`, a full manual build with
`scripts/docs-build.sh`) hold a place at once; the places are folders under /tmp/ideil-gate, shared
by every checkout and worktree. A place is taken by creating its folder (`mkdir`, atomic), and only
the first LIMIT names can be taken, so two takers can never hold three places; `free` and `status`
still read all N names, so a holder of an older place (slot3 to slot5) frees it as before.

    python3 -I scripts/gate-slot.py take <id>    wait for a free place and take it (exit 3: still
                                                 waiting after nine minutes, run it again)
    python3 -I scripts/gate-slot.py free <id>    give back every place <id> holds (also on failure)
    python3 -I scripts/gate-slot.py status       who holds which place

A place older than 50 minutes is treated as abandoned. The same file may also be run as
/tmp/ideil-gate-slot.py; both copies share the places.
"""
import os
import shutil
import sys
import time

ROOT, N, STALE = "/tmp/ideil-gate", 5, 3000
LIMIT = 2  # heavy runs at once: three side by side timed each other out; the first LIMIT names


def owner(d):
    """The owner line of place directory `d`, or None when the place is free."""
    try:
        with open(d + "/owner") as f:
            return f.read().strip()
    except OSError:
        return None


def drop_stale(d):
    """Remove place `d` when it is older than STALE seconds."""
    try:
        if time.time() - os.path.getmtime(d) > STALE:
            shutil.rmtree(d, ignore_errors=True)
    except OSError:
        pass


def main():
    """Run one command; the exit status is 0, or 3 when `take` is still waiting."""
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    who = sys.argv[2] if len(sys.argv) > 2 else "?"
    root = os.environ.get("GATE_SLOT_ROOT") if cmd != "selftest" else None
    if root:
        globals()["ROOT"] = root
    os.makedirs(ROOT, exist_ok=True)
    places = [f"{ROOT}/slot{i}" for i in range(1, N + 1)]
    if cmd == "free":
        for d in places:
            o = owner(d)
            if o and o.split()[0] == who:
                shutil.rmtree(d, ignore_errors=True)
        return 0
    if cmd == "status":
        for i, d in enumerate(places, 1):
            print(i, owner(d) or "free")
        return 0
    if cmd == "selftest":
        return selftest()
    if cmd != "take":
        print(__doc__, file=sys.stderr)
        return 2
    for _ in range(540):
        if sum(1 for d in places if owner(d)) >= LIMIT:
            for d in places:
                drop_stale(d)
            time.sleep(1)
            continue
        for i, d in enumerate(places[:LIMIT], 1):
            try:
                os.mkdir(d)
                with open(d + "/owner", "w") as f:
                    f.write(f"{who} {time.ctime()}")
                print("slot", i)
                return 0
            except FileExistsError:
                drop_stale(d)
        time.sleep(1)
    return 3


def selftest():
    """Two takes hold the two places; a third waits (it is not given a third place); a free
    lets it in; a holder of an older name (slot5) is counted and freed. Runs on a scratch root."""
    global ROOT
    import subprocess, tempfile
    keep, ROOT = ROOT, tempfile.mkdtemp(prefix="gate-slot-selftest.")
    ok = True
    try:
        def run(*a, timeout=None):
            """The tool itself on the scratch root, `a` its arguments."""
            env = dict(os.environ, GATE_SLOT_ROOT=ROOT)
            return subprocess.run([sys.executable, "-I", __file__, *a], env=env, timeout=timeout,
                                  capture_output=True, text=True)
        ok &= run("take", "A").returncode == 0 and run("take", "B").returncode == 0
        try:
            run("take", "C", timeout=3)
            ok = False  # a third place was given
        except subprocess.TimeoutExpired:
            pass
        held = [owner(f"{ROOT}/slot{i}") for i in range(1, N + 1)]
        ok &= sum(1 for h in held if h) == 2
        run("free", "A")
        ok &= run("take", "C").returncode == 0
        run("free", "B"); run("free", "C")
        os.mkdir(f"{ROOT}/slot5")
        with open(f"{ROOT}/slot5/owner", "w") as f:
            f.write("OLD now")
        ok &= run("take", "D").returncode == 0
        try:
            run("take", "E", timeout=3)
            ok = False  # the old holder must count
        except subprocess.TimeoutExpired:
            pass
        run("free", "OLD")
        ok &= not os.path.isdir(f"{ROOT}/slot5")
    finally:
        shutil.rmtree(ROOT, ignore_errors=True)
        ROOT = keep
    print("gate-slot: selftest " + ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
