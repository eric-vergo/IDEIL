#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# QA-2 (round 6): writes a randomised IDEIL_GUI_SCRIPT for a soak of the GUI on a real project.
#   python3 -I qa2_gui_monkey.py --seed N --seconds S [--cols 140 --rows 40] > monkey.txt
# The same seed gives the same script. Steps: keys (editing, navigation, Cmd chords that are not
# Quit), typed Lean / TeX text, presses, wheels and drags on random cells, menu items from an
# allow-list (no Quit, no Close Folder, no Delete), and every 40 steps an `expect` on the frame so
# that a hang fails the run (the app exits 3) instead of passing silently. Ends with `quit`.
# Python, not Lean: it only writes a text file for the scripted GUI driver, from outside the app.
import argparse
import random

# Keys a user presses while editing; `s-` is Cmd, `C-` the Control key, `A-` Option.
KEYS = ["Enter", "Tab", "S-Tab", "BS", "Del", "Up", "Down", "Left", "Right", "Home", "End",
        "PgUp", "PgDn", "Esc", "Esc", "s-z", "s-S-z", "s-a", "s-c", "s-v", "s-x", "s-s", "s-f",
        "s-S-f", "s-p", "s-S-p", "s-b", "s-j", "s-Slash", "s-w", "s-d", "s-Left", "s-Right",
        "s-Up", "s-Down", "A-Left", "A-Right", "A-Up", "A-Down", "A-BS", "S-Left", "S-Right",
        "S-Up", "S-Down", "C-1", "C-2", "C-3", "C-Minus", "C-S-Minus", "F8", "S-F8", "F9",
        "F12", "s-Space", "s-=", "s-Minus", "s-0", "s-k", "s-1", "s-2", "s-\\"]
# Text fragments: Lean, abbreviations, TeX in comments, brackets.
TEXT = ["theorem t : 1 = 1 := rfl", "def f (n : Nat) : Nat := n + 1", "\\alpha", "\\to ",
        "-- $\\frac{a}{b}$ ", "/-- $$\\sum_{k=1}^n k$$ -/", "sorry", "#check Nat.succ",
        "(((", ")))", "{}", "[x, y]", "by simp", "example : True := by trivial", "xyz",
        "#eval 1 + 1", "  ", "import Mathlib", "$x^2$", "\\(\\sqrt{2}\\)", "αβγ ∀ ∃"]
# Menu items (Menu, Item) a soak may choose; destructive or session-ending ones are left out.
MENUS = [("View", "Toggle Sidebar"), ("View", "Toggle Infoview"), ("View", "Toggle Panel"),
         ("View", "Problems"), ("View", "Command Palette…"), ("View", "Zoom In"),
         ("View", "Zoom Out"), ("View", "Reset Zoom"), ("View", "Error Lens"),
         ("View", "Split Editor Right"), ("View", "Join Editors"), ("View", "Welcome"),
         ("View", "Light 2026 Theme"), ("View", "Dark 2026 Theme"), ("View", "Move Tab to Other Group"),
         ("View", "Markdown: Open Preview"), ("View", "Color Theme Editor"),
         ("Go", "Go to Definition"), ("Go", "Back"), ("Go", "Forward"), ("Go", "Go to File…"),
         ("Go", "Go to Symbol…"), ("Go", "Next Problem"), ("Go", "Previous Problem"),
         ("Go", "Next Tab"), ("Go", "Previous Tab"), ("Go", "Find All References"),
         ("Edit", "Undo"), ("Edit", "Redo"), ("Edit", "Find"), ("Edit", "Find in Files…"),
         ("Edit", "Toggle Line Comment"), ("Edit", "Trigger Completion"), ("Edit", "Duplicate Line"),
         ("Lean", "Show Hover"), ("Lean", "Quick Fix…"), ("Blueprint", "Sorry Tracker"),
         ("Blueprint", "Open"), ("Blueprint", "Reveal in Blueprint"), ("Help", "Key Reference"),
         ("Git", "Refresh"), ("Terminal", "Toggle Terminal"), ("File", "Save"),
         ("Edit", "Find: Toggle Regular Expression"), ("Edit", "Find: Toggle Whole Word")]


def step(r, cols, rows):
    """One random step (a line of the script) for a window of cols x rows cells."""
    k = r.random()
    if k < 0.35:
        return "key " + r.choice(KEYS)
    if k < 0.55:
        return "type " + r.choice(TEXT)
    if k < 0.72:
        btn = "right" if r.random() < 0.1 else "left"
        cnt = r.choice([1, 1, 1, 2])
        return "mouse click %d %d %s %d" % (r.randrange(cols), r.randrange(rows), btn, cnt)
    if k < 0.80:
        return "mouse wheel %d %d %d" % (r.randrange(cols), r.randrange(rows), r.randint(-8, 8))
    if k < 0.84:
        x, y = r.randrange(cols), r.randrange(rows)
        return "move %d %d" % (x, y)
    if k < 0.88:
        a, b, c, d = r.randrange(cols), r.randrange(rows), r.randrange(cols), r.randrange(rows)
        return "mouse press %d %d\nmouse drag %d %d\nmouse release %d %d" % (a, b, c, d, c, d)
    if k < 0.97:
        m, i = r.choice(MENUS)
        return "menu %s %s" % (m, i)
    return "resize %d %d pt" % (r.choice([900, 1100, 1440, 1700]), r.choice([600, 800, 900, 1000]))


def main():
    """Parse the options and print the script on stdout."""
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, required=True)
    ap.add_argument("--seconds", type=int, default=300)
    ap.add_argument("--cols", type=int, default=140)
    ap.add_argument("--rows", type=int, default=40)
    a = ap.parse_args()
    r = random.Random(a.seed)
    print("# QA-2 GUI soak, seed %d, about %d s" % (a.seed, a.seconds))
    print("resize 1440 900 pt")
    print("wait 3000")
    spent, n = 0, 0
    while spent < a.seconds * 1000:
        print(step(r, a.cols, a.rows))
        w = r.choice([30, 60, 100, 150, 250, 400, 800])
        print("wait %d" % w)
        spent += w + 15
        n += 1
        if n % 40 == 0:
            # a frame must come within 30 s: the hang check; the probe line is the progress mark
            print("expect 30000 lines !~ ZZZZnever")
            print("probe tab")
    print("key Esc")
    print("key Esc")
    print("quit")


if __name__ == "__main__":
    main()
