# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
"""QA driver for the math preview in the terminal `ideil`.

    python3 docs/qa/round7/tools/tui_math.py <workdir> [case ...] > out.txt

Run from the repository root through tests/pty/harness_py.py. It prints the screen after each step
(for reading) and a few measured timings. The workdir holds copies of the test files, which get
edited. With no case names after the workdir it runs typing, fixtures, approx, long_doc and toggle;
`abbrev`, `mouse`, `verso_and_config` and `diag` can be named too. A failing case is reported and
the next one runs. Run by hand, never by a test suite or shipped in the app. Python because it
drives the real `ideil` through tests/pty/harness_py.py (pexpect and pyte) from outside the process
under test, and there is no Lean equivalent.
"""
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "..", "..", "tests", "pty"))
from harness_py import App  # noqa: E402

W = sys.argv[1]
ENV = {"IDEIL_ENGINE": "off", "IDEIL_MATH_PREVIEW": "on"}


def show(app, title):
    """Print the heading `title` and the whole screen."""
    print("=" * 20, title)
    print(app.text())
    sys.stdout.flush()


def settle(app, t=0.6):
    """Wait `t` seconds for the app to repaint."""
    time.sleep(t)


def typing():
    """Type TeX formulas into a docstring and a line comment of Typing.lean, move the caret, undo,
    redo and save, printing the screen after each step and the file on disk.
    """
    app = App(os.path.join(W, "Typing.lean"), 100, 30, env=ENV)
    app.wait_for("Docstring")
    show(app, "T0 open Typing.lean, preview on by env")
    # line 3: /-- Docstring. -/ : put the caret before ' -/'
    app.send_keys("<Down><Down><End>" + "<Left>" * 3)
    app.send_keys(" The sum $\\sum_{i=0}^n i^2$ and \\(\\alpha + \\beta\\)")
    settle(app)
    show(app, "T1 typed two formulas in the docstring, caret right after the second (inside? at its end)")
    app.send_keys("<Down>")
    settle(app)
    show(app, "T2 caret moved down: both rendered")
    # line comment: line 6 '-- line comment'
    app.send_keys("<Down><Down><End> with $x^2 + y^2 = z^2$ and \\alpha outside")
    settle(app)
    show(app, "T3 line comment: formula + \\alpha outside a formula (abbreviation expected outside)")
    app.send_keys("<Up>")
    settle(app)
    show(app, "T4 caret left the comment line")
    # module doc line 1: '/-! Module doc. -/' -> add a display block
    app.send_keys("<C-Home><End>" + "<Left>" * 3 + " Display $$\\int_0^1 x^2\\,dx = \\frac13$$ end")
    app.send_keys("<Down><Down>")
    settle(app)
    show(app, "T5 module doc with a one-line display block, caret below")
    # undo / redo
    app.send_keys("<C-z>")
    settle(app)
    show(app, "T6 after one undo (C-z)")
    app.send_keys("<C-y>")
    settle(app)
    show(app, "T7 after redo (C-y)")
    app.send_keys("<C-s>")
    settle(app, 1)
    show(app, "T8 saved")
    app.close()
    print("=" * 20, "T9 file on disk")
    print(open(os.path.join(W, "Typing.lean")).read())


def fixtures():
    """Open each fixture file (Doc.lean, Notes.md, Chapter.lean, Bad.lean) with the preview on, and
    Doc.lean with it off, printing the screens.
    """
    for f in ["Doc.lean", "Notes.md", "Chapter.lean", "Bad.lean"]:
        app = App(os.path.join(W, f), 110, 32, env=ENV)
        time.sleep(1.2)
        show(app, "F " + f)
        app.close()
    app = App(os.path.join(W, "Doc.lean"), 110, 32, env={"IDEIL_ENGINE": "off"})
    time.sleep(1.2)
    show(app, "F Doc.lean with the preview OFF (default)")
    app.close()


def approx():
    """Write Approx.md with a list of formulas (each followed by its source in a code span), open it
    with the preview on and print the screen.
    """
    p = os.path.join(W, "Approx.md")
    tex = [r"\sum_{i=0}^n i^2", r"\frac{a+b}{c}", r"\sqrt[3]{x}", r"\int_0^\infty e^{-x^2}dx",
           r"\mathbb{N} \subseteq \mathbb{Z}", r"\forall \epsilon > 0, \exists \delta", r"\binom{n}{k}",
           r"\left( \frac{1}{2} \right)", r"x \mapsto x^{2n+1}", r"\lim_{n \to \infty} a_n",
           r"\begin{pmatrix} a & b \\ c & d \end{pmatrix}", r"\operatorname{int} \pi(R_o V)",
           r"\text{if } x \ne 0", r"\mathcal{O}(n \log n)", r"\hat{x} + \bar{y} + \vec{v}",
           r"\{1,2\} \cup \emptyset", r"a \equiv b \pmod{n}", r"\frac{1"]
    with open(p, "w") as fh:
        fh.write("# Approximations\n\n")
        for i, t in enumerate(tex):
            fh.write("%d. $%s$ | `%s`\n\n" % (i + 1, t, t))
    app = App(p, 120, 45, env=ENV)
    time.sleep(1.2)
    show(app, "A Unicode approximations (rendered | source in a code span)")
    app.close()


def long_doc():
    """Page through Long.lean, print the round-trip timing and memory, then time how long typed
    formulas take to appear.
    """
    app = App(os.path.join(W, "Long.lean"), 120, 40, env=ENV)
    app.wait_for("Lemma")
    show(app, "L0 Long.lean top")
    t0 = time.time()
    for _ in range(10):
        app.send_keys("<PgDn>")
        time.sleep(0.15)
    show(app, "L1 after 10 x PgDn")
    app.send_keys("<C-End>")
    settle(app)
    show(app, "L2 C-End")
    t1 = time.time()
    rss = app.proc_rss() if hasattr(app, "proc_rss") else None
    print("timing: 10 PgDn + C-End round trip %.2f s, rss %s" % (t1 - t0, rss))
    app.send_keys("<C-Home>")
    settle(app)
    # type 30 characters into a docstring formula and time until the last appears
    app.send_keys("<Down><Down><Down><End>")
    t0 = time.time()
    app.send_keys("$\\gamma$" * 4)
    app.wait_for(r"γ", timeout=10)
    print("timing: 32 keys typed + visible %.3f s" % (time.time() - t0))
    show(app, "L3 typed 4 formulas at the end of a line in Long.lean (caret after them)")
    app.close()


def toggle():
    """Toggle the math preview from the palette in Doc.lean and search for text inside a concealed
    formula, printing the screens.
    """
    app = App(os.path.join(W, "Doc.lean"), 110, 32, env={"IDEIL_ENGINE": "off"})
    time.sleep(1)
    app.send_keys("<F1>")
    app.send_keys("toggle math")
    time.sleep(0.6)
    show(app, "G0 palette: toggle math")
    app.send_keys("<Enter>")
    time.sleep(0.8)
    show(app, "G1 toggled on via the command")
    # find a formula's text
    app.send_keys("<C-f>")
    app.send_keys("alpha")
    time.sleep(0.6)
    show(app, "G2 find 'alpha' with the preview on (match inside a concealed span)")
    app.send_keys("<Esc>")
    app.close()


def abbrev():
    """Abbreviations while typing TeX: which delimiters protect a backslash typed left to right."""
    cases = [("Ab.lean", "-- c ", ["$\\alpha$", "$$\\alpha$$", "\\(\\alpha\\)", "\\[\\alpha\\]", "$`\\alpha`"]),
             ("Ab.md", "", ["$\\alpha$", "$$\\alpha$$", "\\(\\alpha\\)", "\\[\\alpha\\]"]),
             ("AbDoc.lean", "/-- d ", ["$\\alpha$", "$$\\alpha$$", "\\(\\alpha\\)", "\\[\\alpha\\]"])]
    for name, prefix, forms in cases:
        p = os.path.join(W, name)
        open(p, "w").write("\n")
        app = App(p, 100, 20, env=ENV)
        time.sleep(0.8)
        app.send_keys(prefix)
        for f in forms:
            app.send_keys(f + " ")
            time.sleep(0.3)
        if prefix.startswith("/--"):
            app.send_keys("-/")
        app.send_keys("<C-s>")
        time.sleep(0.8)
        app.close()
        print("=" * 20, "B typed into", name, ":", open(p).read().strip())
    # inside a closed \( \) span: put the caret inside and type \beta
    p = os.path.join(W, "Ab2.lean")
    open(p, "w").write("-- c \\(x\\) and $$y$$\n")
    app = App(p, 100, 20, env=ENV)
    time.sleep(0.8)
    app.send_keys("<Home>" + "<Right>" * 8 + "\\beta ")
    app.send_keys("<End>" + "<Left>" * 3 + "\\gamma ")
    app.send_keys("<C-s>")
    time.sleep(0.8)
    app.close()
    print("=" * 20, "B2 typed inside closed spans:", open(p).read().strip())


def mouse():
    """SGR mouse presses on concealed spans and block rows (the harness's raw stream)."""
    app = App(os.path.join(W, "Doc.lean"), 110, 32, env=ENV)
    time.sleep(1.2)

    def click(col, row, title):
        """Send an SGR mouse press and release at the 0-based cell (`col`, `row`) and print the
        status position and rows 2 to 7 under the heading `title`.
        """
        # SGR 1006, 1-based: press and release
        app.proc.send(("\x1b[<0;%d;%dM\x1b[<0;%d;%dm" % (col + 1, row + 1, col + 1, row + 1)).encode())
        time.sleep(0.6)
        t = app.text().split("\n")
        print("=" * 10, title, "->", [r for r in t if "Ln " in r][-1].split("|")[0].strip()[-14:])
        for r in t[2:8]:
            print("  |" + r.rstrip())
    line = app.row(3)
    c = line.index("α")
    click(c, 3, "press on the rendered α (row 3, col %d)" % c)
    click(c + 2, 3, "press two cells right (on '+')")
    click(10, 5, "press on the display block row of line 5 (row 5)")
    click(100, 3, "press far right of line 4 (past the end)")
    app.close()


def verso_and_config():
    """Type a Verso formula into Chapter.lean, then toggle the preview through the palette with a
    private config file and print the config and the first rows after relaunches with and without
    IDEIL_MATH_PREVIEW=off.
    """
    p = os.path.join(W, "Chapter.lean")
    app = App(p, 110, 32, env=ENV)
    time.sleep(1)
    app.send_keys("<C-End>")
    app.send_keys("<Enter>Verso text $`\\alpha + \\beta` and a comment-less \\gamma")
    time.sleep(0.6)
    app.send_keys("<C-s>")
    time.sleep(0.6)
    app.close()
    print("=" * 10, "Verso typed:", open(p).read().strip().split("\n")[-1])
    cfgd = os.path.join(W, "cfg")
    os.makedirs(cfgd, exist_ok=True)
    cfg = os.path.join(cfgd, "config")
    if os.path.exists(cfg):
        os.remove(cfg)
    app = App(os.path.join(W, "Doc.lean"), 110, 32, env={"IDEIL_ENGINE": "off", "IDEIL_CONFIG": cfg})
    time.sleep(1)
    app.send_keys("<F1>")
    app.send_keys("toggle math preview")
    time.sleep(0.5)
    app.send_keys("\r")
    time.sleep(0.8)
    app.send_keys("<C-q>")
    time.sleep(1.5)
    app.close()
    print("=" * 10, "config after toggling on:", open(cfg).read().replace("\n", " | ") if os.path.exists(cfg) else "(none)")
    app = App(os.path.join(W, "Doc.lean"), 110, 32, env={"IDEIL_ENGINE": "off", "IDEIL_CONFIG": cfg})
    time.sleep(1.2)
    print("=" * 10, "relaunch row 3:", app.row(3).rstrip())
    app.close()
    app = App(os.path.join(W, "Doc.lean"), 110, 32, env={"IDEIL_ENGINE": "off", "IDEIL_CONFIG": cfg,
                                                          "IDEIL_MATH_PREVIEW": "off"})
    time.sleep(1.2)
    print("=" * 10, "relaunch with IDEIL_MATH_PREVIEW=off row 3:", app.row(3).rstrip())
    app.send_keys("<C-q>")
    time.sleep(1.5)
    app.close()
    print("=" * 10, "config after the override run:", open(cfg).read().replace("\n", " | "))


def diag():
    """Open two files with an unterminated or trailing math comment on the embedded engine with the
    error lens on, and print the screens.
    """
    p = os.path.join(W, "Diag.lean")
    open(p, "w").write("def a := 1\n\n/-- Ends here $x^2$ and $\\alpha$ -/\n")
    p2 = os.path.join(W, "Diag2.lean")
    open(p2, "w").write("def a := 1\n/-- doc $y$ -/\n#check a\n/- unterminated $z^2$ comment\n")
    for f in [p, p2]:
        app = App(f, 110, 20, env={"IDEIL_MATH_PREVIEW": "on", "IDEIL_ENGINE": "embedded", "IDEIL_ERROR_LENS": "on"})
        time.sleep(8)
        app.send_keys("<C-Home>")
        time.sleep(0.5)
        show(app, "D " + os.path.basename(f) + " embedded engine, error lens on")
        app.close()


if __name__ == "__main__":
    which = sys.argv[2:] or ["typing", "fixtures", "approx", "long_doc", "toggle"]
    for w in which:
        try:
            globals()[w]()
        except Exception as e:  # keep going; the failure is part of the record
            print("!!", w, "raised", repr(e))
