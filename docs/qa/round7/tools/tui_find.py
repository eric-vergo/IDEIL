"""QA-1 (round 6): find / replace / project search with whole word and regex in the terminal `ideil`.
python3 docs/qa/round7/tools/tui_find.py <workdir>   (prints the find row, message row and buffer per step)"""
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "..", "..", "tests", "pty"))
from harness_py import App  # noqa: E402

W = sys.argv[1]
TEXT = "foo_bar foo' x.foo foo Foo\nt1 t22 t333 aaa\nα αβ β.α\n\nend $5 a.b a+b (x)\n"


def rows(app, title, n=6):
    time.sleep(0.5)
    t = app.text().split("\n")
    print("=" * 10, title)
    for r in t[:n]:
        if r.strip():
            print("  |" + r.rstrip())
    for r in t[-5:]:
        if r.strip():
            print("  >" + r.rstrip())
    sys.stdout.flush()


def fresh(name="f.lean", text=TEXT):
    p = os.path.join(W, name)
    open(p, "w").write(text)
    app = App(p, 110, 24, env={"IDEIL_ENGINE": "off"})
    time.sleep(0.8)
    return app, p


def find_cases():
    pats = [("foo", ""), ("foo", "w"), ("Foo", ""), ("^t", "r"), ("\\d+$", "r"), ("a*", "r"), ("^$", "r"),
            ("\\bα", "r"), ("α", "w"), ("a.b", ""), ("a.b", "r"), ("a\\.b", "r"), ("(x)", "r"), ("\\(x\\)", "r"),
            ("(?i)foo", "r"), ("(?=a)", "r"), ("(a)\\1", "r"), ("t\\d{2,}", "r"), ("t\\d{2,1}", "r"), ("[", "r"),
            ("*", "r"), ("\\", "r"), ("a|", "r"), ("$5", ""), ("$5", "r"), ("\\$5", "r"), ("foo|bar", "rw")]
    for pat, mode in pats:
        app, _ = fresh()
        app.send_keys("<C-f>")
        app.send_keys(pat)
        if "w" in mode:
            app.send_keys("\x1bw")
        if "r" in mode:
            app.send_keys("\x1br")
        rows(app, "find %r mode=%s" % (pat, mode), 0)
        app.close()


def replace_cases():
    reps = [("t(\\d+)", "n$1", "r"), ("(\\w+)_(\\w+)", "$2_$1", "r"), ("foo", "[$&]", "r"), ("foo", "$&", ""),
            ("a*", "-", "r"), ("^", "> ", "r"), ("$", ";", "r"), ("t(\\d)", "$10", "r"), ("t(\\d)", "$$1", "r"),
            ("t(\\d)", "$2", "r"), ("foo", "bar", "w"), ("\\b", "|", "r")]
    for pat, rep, mode in reps:
        app, p = fresh()
        app.send_keys("<C-f>")
        app.send_keys(pat)
        if "w" in mode:
            app.send_keys("\x1bw")
        if "r" in mode:
            app.send_keys("\x1br")
        app.send_keys("<C-f>")  # second Ctrl-F: the replace row (scenario 111)
        app.send_keys(rep)
        app.send_keys("\x1b\r")  # Alt-Enter: replace all
        time.sleep(0.8)
        rows(app, "replace %r -> %r mode=%s" % (pat, rep, mode), 6)
        app.send_keys("<C-s>")
        time.sleep(0.6)
        app.close()
        print("    disk:", open(p).read().replace("\n", "⏎"))


def project_search():
    d = os.path.join(W, "proj")
    os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "A.lean"), "w").write("theorem t1 : 1 = 1 := rfl\ntheorem t22 : 2 = 2 := rfl\n")
    open(os.path.join(d, "B.lean"), "w").write("def foo_bar := 1\ndef foo := 2\n-- foo.bar\n")
    app = App([d, os.path.join(d, "A.lean")], 120, 30, env={"IDEIL_ENGINE": "off"})
    time.sleep(1)
    for pat in ["foo", "t\\d+", "["]:
        app.send_keys("\x1bF")  # Alt-Shift-F
        time.sleep(0.4)
        app.send_keys(pat + "\r")
        time.sleep(1.2)
        rows(app, "project search %r (default toggles)" % pat, 30)
    app.close()


def project_regex():
    d = os.path.join(W, "proj2")
    os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "A.lean"), "w").write("theorem t1 : 1 = 1 := rfl\ntheorem t22 : 2 = 2 := rfl\n")
    open(os.path.join(d, "B.lean"), "w").write("def foo_bar := 1\ndef foo := 2\n-- foo.bar t3\n")
    app = App([d, os.path.join(d, "B.lean")], 120, 30, env={"IDEIL_ENGINE": "off"})
    time.sleep(1)

    def palette(cmd):
        app.send_keys("<F1>")
        time.sleep(0.3)
        app.send_keys(cmd)
        time.sleep(0.4)
        app.send_keys("\r")
        time.sleep(0.5)
    palette("Search: Toggle Regular Expression")
    rows(app, "after Search: Toggle Regular Expression (empty query)", 0)
    app.send_keys("\x1bF")
    time.sleep(0.4)
    app.send_keys("t(\\d+)\r")
    time.sleep(1.2)
    rows(app, "project search t(\\d+) regex on", 30)
    palette("Search: Toggle Whole Word")
    app.send_keys("\x1bF")
    time.sleep(0.4)
    app.send_keys("<C-a><C-k>foo\r")
    time.sleep(1.2)
    rows(app, "project search foo, regex + whole word", 30)
    app.send_keys("\x1bF")
    time.sleep(0.4)
    app.send_keys("<C-a><C-k>(\r")
    time.sleep(1.2)
    rows(app, "project search ( invalid", 30)
    # replace in files with a capture
    palette("Search: Toggle Whole Word")
    palette("Replace in Files")
    time.sleep(0.3)
    app.send_keys("<C-a><C-k>t(\\d+)\r")
    time.sleep(0.8)
    rows(app, "replace in files: query entered", 30)
    app.send_keys("n$1x\r")
    time.sleep(1.5)
    rows(app, "replace in files: replacement entered", 30)
    app.send_keys("y")
    time.sleep(0.3)
    app.send_keys("\r")
    time.sleep(1.5)
    rows(app, "replace in files: confirmed?", 30)
    app.close()
    for f in ["A.lean", "B.lean"]:
        print("    disk", f, open(os.path.join(d, f)).read().replace("\n", "⏎"))


if __name__ == "__main__":
    for w in sys.argv[2:] or ["find_cases", "replace_cases", "project_search"]:
        try:
            globals()[w]()
        except Exception as e:
            print("!!", w, "raised", repr(e))
