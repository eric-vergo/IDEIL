# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""VS Code guard: prove that a harness session left the user's VS Code and its data alone.

  python3 -I vscode_guard.py snapshot <file>          record the watched paths and processes
  python3 -I vscode_guard.py compare <file> [lsof]    exit 1 on a change the scratch copy made
  python3 -I vscode_guard.py lsof <pid>...            print open files of these pids under the roots
  python3 -I vscode_guard.py selftest                 a planted change in a fake home must fail

Watched, under the real home (the account database's; VSCODE_GUARD_HOME in the selftest):
- the installed app `/Applications/Visual Studio Code.app` (VSCODE_GUARD_APP): the bundle folder,
  Info.plist, the code signature and every file of Contents/MacOS (size and mtime);
- `~/Library/Application Support/Code` (three levels), `~/.vscode` and `~/.vscode-shared` (two
  levels): kind, size and mtime of each entry;
- the login keychain file's mtime (a note only: every app writes it);
- one level of ~/Library/Preferences, Application Support, Caches, Saved Application State,
  HTTPStorages, WebKit, Logs/DiagnosticReports and Application Support/CrashReporter: every new or
  changed entry is listed; one named for the copy (its bundle id) or a crash report of the copy
  (its header names that bundle id or a path in the scratch folder: the only files whose contents
  are read) that is new or changed is a failure (one that is gone was removed by someone else: the
  fence keeps the copy from writing there);
- every `com.microsoft.VSCode*` entry of ~/Library/Preferences, Caches, HTTPStorages, WebKit and
  Saved Application State;
- the installed app's processes (pid and start time).
Only metadata is read (stat, ps, lsof): never a file's contents. The user's own VS Code keeps
running beside the harness and writes its folders all the time, so a changed mtime under them is
listed but is not by itself a failure. A failure is evidence that the scratch copy did it:
(1) any change to the installed app bundle; (2) a new or changed path that names the scratch copy's
commit or version, or its Crashpad / logs signature (`VSCODE_GUARD_MARKERS`); (3) a process of the
installed app that disappeared or restarted, or a new one whose parent is not the installed app;
(4) an `lsof` record (the harness samples its own process tree during a session) naming a path
under the watched roots. Exit status: 0 clean, 1 a failure (printed), 2 bad usage.
Python, not Lean: it runs around the harness from outside both apps and must work without a build.
"""

import json
import os
import pwd
import subprocess
import sys
import tempfile

APP = os.environ.get("VSCODE_GUARD_APP", "/Applications/Visual Studio Code.app")
PREFIXES = ["Preferences", "Caches", "HTTPStorages", "WebKit", "Saved Application State"]
# Library folders scanned one level deep for anything new or changed (every app's entries).
LIBRARY = ["Preferences", "Application Support", "Caches", "Saved Application State",
           "HTTPStorages", "WebKit", "Logs/DiagnosticReports", "Application Support/CrashReporter"]
# Names that only the scratch copy uses (its bundle ids, old and current).
OWN_NAMES = ["parityharness", "org.ideil.harness"]


def guard_home():
    """The home directory whose VS Code folders are watched: the account's, from the account database
    (whatever HOME or IDEIL_REAL_HOME say; the harness runs under a scratch HOME), or VSCODE_GUARD_HOME (the
    selftest's fake home)."""
    return os.environ.get("VSCODE_GUARD_HOME") or pwd.getpwuid(os.getuid()).pw_dir


def roots(home):
    """The watched data roots under `home` with their walk depth (only those that exist)."""
    out = [(os.path.join(home, "Library", "Application Support", "Code"), 3),
           (os.path.join(home, ".vscode"), 2), (os.path.join(home, ".vscode-shared"), 2)]
    for sub in PREFIXES:
        d = os.path.join(home, "Library", sub)
        try:
            names = sorted(os.listdir(d))
        except OSError:
            continue
        out.extend((os.path.join(d, n), 1) for n in names if n.startswith("com.microsoft.VSCode"))
    return [(p, k) for p, k in out if os.path.lexists(p)]


def stat_entry(path):
    """Kind, size and mtime (ns) of one path, from lstat only; None when it is gone."""
    try:
        st = os.lstat(path)
    except OSError:
        return None
    kind = "link" if os.path.islink(path) else "dir" if os.path.isdir(path) else "file"
    return {"kind": kind, "size": st.st_size, "mtime": st.st_mtime_ns}


def walk(path, depth):
    """Every entry under `path` down to `depth` levels, as {path: stat_entry}."""
    out = {}
    e = stat_entry(path)
    if e is None:
        return out
    out[path] = e
    if depth > 0 and e["kind"] == "dir":
        try:
            names = sorted(os.listdir(path))
        except OSError:
            return out
        for n in names:
            out.update(walk(os.path.join(path, n), depth - 1))
    return out


def app_entries(app):
    """The installed app's bundle folder, Info.plist, signature and Contents/MacOS files."""
    out = {}
    for rel in ["", "Contents/Info.plist", "Contents/_CodeSignature/CodeResources"]:
        p = os.path.join(app, rel) if rel else app
        out[p] = stat_entry(p)
    macos = os.path.join(app, "Contents", "MacOS")
    try:
        for n in sorted(os.listdir(macos)):
            out[os.path.join(macos, n)] = stat_entry(os.path.join(macos, n))
    except OSError:
        pass
    return out


def app_processes(app):
    """The installed app's processes: {pid: [ppid, start time, command]} from ps (read only)."""
    try:
        txt = subprocess.run(["ps", "-axo", "pid=,ppid=,lstart=,comm="], capture_output=True,
                             text=True, check=False).stdout
    except OSError:
        return {}
    out = {}
    for line in txt.splitlines():
        parts = line.split(None, 7)
        if len(parts) == 8 and parts[7].startswith(app + "/"):
            out[parts[0]] = [parts[1], " ".join(parts[2:7]), parts[7]]
    return out


def scan(home, app):
    """The whole snapshot: data entries, app entries and app processes."""
    data = {}
    for p, depth in roots(home):
        data.update(walk(p, depth))
    lib = {}
    for sub in LIBRARY:
        d = os.path.join(home, "Library", sub)
        try:
            names = sorted(os.listdir(d))
        except OSError:
            continue
        for n in names:
            lib[os.path.join(d, n)] = stat_entry(os.path.join(d, n))
    kc = os.path.join(home, "Library", "Keychains", "login.keychain-db")
    return {"home": home, "app": app, "data": data, "appfiles": app_entries(app),
            "procs": app_processes(app), "keychain": stat_entry(kc), "library": lib}


def markers():
    """Strings that only the scratch copy would put into a path (its commit and version)."""
    env = os.environ.get("VSCODE_GUARD_MARKERS", "")
    return [m for m in env.split(",") if m]


def own_crash_report(path):
    """True for a crash report (.ips) whose header names one of the copy's bundle ids or whose
    process path lies in the scratch folder (a helper keeps Microsoft's helper bundle id)."""
    if not path.endswith(".ips"):
        return False
    try:
        with open(path, errors="replace") as f:
            head = f.read(20000)
    except OSError:
        return False
    return any(n in head for n in OWN_NAMES + markers())


def lsof_paths(pids, home):
    """Open files of `pids` that lie under the watched roots or the installed app."""
    if not pids:
        return []
    try:
        txt = subprocess.run(["lsof", "-n", "-P", "-F", "n", "-p", ",".join(pids)],
                             capture_output=True, text=True, check=False).stdout
    except OSError:
        return []
    watched = [p for p, _ in roots(home)] + [APP]
    hits = []
    for line in txt.splitlines():
        if line.startswith("n"):
            path = line[1:]
            if any(path == w or path.startswith(w + "/") for w in watched):
                hits.append(path)
    return sorted(set(hits))


def compare(old, new, lsof_file=None):
    """(failures, notes): what the scratch copy did, and the user's own churn."""
    fails, notes = [], []
    for p in sorted(set(old["appfiles"]) | set(new["appfiles"])):
        if old["appfiles"].get(p) != new["appfiles"].get(p):
            fails.append(f"installed app changed: {p}")
    marks = markers()
    for p in sorted(set(old["data"]) | set(new["data"])):
        a, b = old["data"].get(p), new["data"].get(p)
        if a == b:
            continue
        what = "new" if a is None else "gone" if b is None else "changed"
        if b is not None and any(m in p for m in marks):
            fails.append(f"{what} with a scratch-copy marker: {p}")
        else:
            notes.append(f"{what}: {p}")
    for pid, (ppid, start, comm) in old["procs"].items():
        now = new["procs"].get(pid)
        if now is None or now[1] != start:
            if ppid == "1":
                fails.append(f"installed app process gone or restarted: {pid} {comm}")
            else:
                notes.append(f"installed app helper ended (its own lifecycle): {pid} {comm}")
    for pid, (ppid, start, comm) in new["procs"].items():
        if pid not in old["procs"] and ppid not in new["procs"] and ppid not in old["procs"]:
            if ppid != "1":
                fails.append(f"new installed-app process with a foreign parent: {pid} {comm}")
            else:
                notes.append(f"new installed-app main process (the user's): {pid} {comm}")
    for p in sorted(set(old.get("library", {})) | set(new.get("library", {}))):
        a, b = old.get("library", {}).get(p), new.get("library", {}).get(p)
        if a == b or p in old["data"] or p in new["data"]:
            continue
        what = "new" if a is None else "gone" if b is None else "changed"
        base = os.path.basename(p)
        if b is not None and (any(n in base for n in OWN_NAMES) or own_crash_report(p)):
            fails.append(f"{what} in the real Library by the scratch copy: {p}")
        else:
            notes.append(f"{what} (another app's): {p}")
    if old.get("keychain") != new.get("keychain"):
        notes.append("login keychain file changed (any app can; the copy runs with --use-mock-keychain)")
    if lsof_file and os.path.exists(lsof_file):
        with open(lsof_file) as f:
            for line in f:
                if line.strip():
                    fails.append(f"scratch copy had open: {line.strip()}")
    return fails, notes


def write(path, snap):
    """Writes a snapshot as JSON."""
    with open(path, "w") as f:
        json.dump(snap, f)


def read(path):
    """Reads a snapshot (exit 2 when it cannot be read)."""
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError) as e:
        print(f"vscode-guard: cannot read {path}: {e}", file=sys.stderr)
        sys.exit(2)


def report(fails, notes):
    """Prints the result and returns the exit status."""
    for n in notes[:40]:
        print(f"  note: {n}")
    if len(notes) > 40:
        print(f"  note: … {len(notes) - 40} more user-side changes")
    for f in fails:
        print(f"  FAIL: {f}")
    print(f"vscode-guard: {'FAIL' if fails else 'clean'} ({len(fails)} failures, "
          f"{len(notes)} user-side changes listed)")
    return 1 if fails else 0


def selftest():
    """A fake home and app: an untouched pair is clean; a planted marker write, a preferences file
    named for the copy and an app change each fail."""
    with tempfile.TemporaryDirectory() as d:
        home, app = os.path.join(d, "home"), os.path.join(d, "Fake.app")
        os.makedirs(os.path.join(home, "Library", "Application Support", "Code", "logs"))
        os.makedirs(os.path.join(app, "Contents", "MacOS"))
        open(os.path.join(app, "Contents", "Info.plist"), "w").close()
        s0 = scan(home, app)
        clean = not compare(s0, scan(home, app))[0]
        os.environ["VSCODE_GUARD_MARKERS"] = "deadbeef"
        os.makedirs(os.path.join(home, "Library", "Application Support", "Code", "CachedData",
                                 "deadbeef"))
        marked = bool(compare(s0, scan(home, app))[0])
        os.environ["VSCODE_GUARD_MARKERS"] = ""
        s1 = scan(home, app)
        os.makedirs(os.path.join(home, "Library", "Preferences"), exist_ok=True)
        open(os.path.join(home, "Library", "Preferences", "local.parityharness.code.plist"),
             "w").close()
        prefs = bool(compare(s1, scan(home, app))[0])
        with open(os.path.join(app, "Contents", "Info.plist"), "w") as f:
            f.write("x")
        appchg = bool(compare(s0, scan(home, app))[0])
    ok = clean and marked and appchg and prefs
    print(f"vscode-guard selftest: clean={clean} marker-caught={marked} app-caught={appchg} "
          f"prefs-caught={prefs}: "
          f"{'PASS' if ok else 'FAIL'}")
    return 0 if ok else 1


def main(argv):
    """Command-line entry: snapshot, compare, lsof or selftest."""
    if len(argv) >= 3 and argv[1] == "snapshot":
        write(argv[2], scan(guard_home(), APP))
        return 0
    if len(argv) >= 3 and argv[1] == "compare":
        old = read(argv[2])
        fails, notes = compare(old, scan(old["home"], old["app"]),
                               argv[3] if len(argv) > 3 else None)
        return report(fails, notes)
    if len(argv) >= 3 and argv[1] == "lsof":
        for p in lsof_paths(argv[2:], guard_home()):
            print(p)
        return 0
    if len(argv) == 2 and argv[1] == "selftest":
        return selftest()
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
