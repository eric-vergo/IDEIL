#!/usr/bin/env bash
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
# Generate the manual's Key Reference and Command Reference chapters from IDEiL's registry, so the
# tables cannot drift from the code.
#
#   bash scripts/docs-reference.sh           write manual/Manual/Guide/KeyReference.lean and
#                                            manual/Manual/Guide/CommandReference.lean
#   bash scripts/docs-reference.sh --check   exit 1 when either file differs from what would be
#                                            written (scripts/docs-coverage.sh runs this)
#
# Input: the registry dump of `lake exe ideil-features` (LeanTests/FeatureDump.lean: every command
# of `Command.all` with its palette title, every menu entry, every key binding of `KeyMap.table` and
# `KeyMap.chords`), the section map manual/coverage.tsv (which section documents each command), and
# the section titles of manual/Manual/**/*.lean (their `tag := "…"`).
# The keys are shown as the app shows them (`KeyMap.guiKeysFor`: the app's own bindings first, then
# the shared ones, `Ctrl-` written `Cmd-` except for the keys macOS keeps, `KeyMap.macLabel`; `Alt`
# written `Option`) and as the terminal shows them (`KeyMap.tuiKeysFor`).
# Environment: LAKE (default ~/.elan/bin/lake).
# Exit status: 0 when written (or current under --check), 1 on a failed build or dump or a stale
# file.
# Shell, not Lean: it builds the dump with lake and feeds it to an embedded python3 that writes the
# chapters; the generator must run when the Lean sources it documents are fresh from the build.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
lake="${LAKE:-$HOME/.elan/bin/lake}"
"$lake" build --wfail ideil-features >/dev/null 2>&1 \
  || { "$lake" build --wfail ideil-features 2>&1 | tail -20; echo "docs-reference: FAIL (build)"; exit 1; }
dump="$(mktemp /tmp/ideil-docs-ref.XXXXXX)"
trap 'rm -f "$dump"' EXIT
./.lake/build/bin/ideil-features >"$dump" || { echo "docs-reference: FAIL (dump)"; exit 1; }
python3 -I - "$dump" "$@" <<'PY'
import os, re, sys

dump, args = sys.argv[1], sys.argv[2:]
check = "--check" in args
ROOT = os.getcwd()
MANUAL = os.path.join(ROOT, "manual")
OUT = {
    "keys": os.path.join(MANUAL, "Manual", "Guide", "KeyReference.lean"),
    "cmds": os.path.join(MANUAL, "Manual", "Guide", "CommandReference.lean"),
}
GENERATED = {os.path.realpath(p) for p in OUT.values()}

# ---------------------------------------------------------------- inputs
commands, menus, keys = [], [], []
for line in open(dump, encoding="utf-8").read().splitlines():
    f = line.split("\t")
    if f[0] == "command":
        commands.append({"key": f[1], "title": f[2], "flags": f[3]})
    elif f[0] == "menu":
        menus.append({"menu": f[1], "title": f[2], "target": f[3], "shell": f[4]})
    elif f[0] == "key":
        keys.append({"label": f[1], "cmd": f[2], "scope": f[3], "gui": f[4] == "gui"})

section_of = {}
for line in open(os.path.join(MANUAL, "coverage.tsv"), encoding="utf-8"):
    if line.startswith("#") or not line.strip():
        continue
    f = line.rstrip("\n").split("\t")
    if len(f) == 3 and f[0] == "command":
        section_of[f[1]] = f[2]

# tags: tag -> (title, chapter tag); chapters in the User Guide's order
tags, chapter_order = {}, []
def scan(path, chapter=None):
    text = open(path, encoding="utf-8").read()
    for m in re.finditer(r'(?m)^(#doc \(Manual\) "(?P<doc>[^"]*)" =>|(?P<h>#+) (?P<title>.*))\n%%%\n(?P<meta>(?:.*\n)*?)%%%', text):
        t = re.search(r'tag := "([^"]+)"', m.group("meta"))
        if not t:
            continue
        title = m.group("doc") if m.group("doc") is not None else m.group("title").strip()
        if m.group("doc") is not None:
            chapter = t.group(1)
        tags[t.group(1)] = (title, chapter)
guide = os.path.join(MANUAL, "Manual", "Guide.lean")
for mod in re.findall(r"\{include \d+ Manual\.Guide\.(\w+)\}", open(guide, encoding="utf-8").read()):
    p = os.path.join(MANUAL, "Manual", "Guide", mod + ".lean")
    if os.path.realpath(p) in GENERATED or not os.path.exists(p):
        continue
    before = set(tags)
    scan(p)
    new = [t for t in tags if t not in before and tags[t][1] == t]
    chapter_order += new

# ---------------------------------------------------------------- key labels (KeyMap)
MAC_OWNED = {"Ctrl-H", "Ctrl-Space", "Ctrl-Tab", "Ctrl-`"}
def mac(label):
    l = label if label in MAC_OWNED else label.replace("Ctrl-", "Cmd-")
    return l.replace("Alt-", "Option-")
def dedup(xs):
    out = []
    for x in xs:
        if x not in out:
            out.append(x)
    return out
# The app's macOS text keys (`Update.macTextKey`) run before the key map while the editor has the
# focus: Cmd-Left / Right / Up / Down (with or without Shift) go to the line's start / end and the
# file's top / bottom, Cmd-Backspace / Cmd-Delete delete to the line's start / end, Option-Left /
# Right move by word; and Control-minus / Control-Shift-minus are Go Back / Forward everywhere.
# A binding with one of those keys does not reach its command in the editor: an editor-only one is
# left out, any other is marked "(outside the editor)". Keep in step with `macTextKey`.
MAC_SHADOWED = {f"{m}{k}" for m in ("Cmd-", "Cmd-Shift-") for k in ("Left", "Right", "Up", "Down")} \
    | {"Cmd-Backspace", "Cmd-Delete"} | {f"{m}{k}" for m in ("Option-", "Option-Shift-") for k in ("Left", "Right")}
MAC_EXTRA = {"wordLeft": [("Option-Left", "editor")], "wordRight": [("Option-Right", "editor")],
             "back": [("Ctrl--", "any")], "forward": [("Ctrl-Shift--", "any")]}
def gui_keys(c):
    bs = [b for b in keys if b["cmd"] == c]
    out = []
    for b in [b for b in bs if b["gui"]] + [b for b in bs if not b["gui"]]:
        l = mac(b["label"])
        if l.startswith("Esc "):  # the terminal's encoding of Alt-<letter>, not an app key
            continue
        if l in MAC_SHADOWED:
            if b["scope"] == "editor":
                continue
            out.append((l, "outside"))
        else:
            out.append((l, b["scope"]))
    return dedup(out + MAC_EXTRA.get(c, []))
def tui_keys(c):
    return dedup([(b["label"], b["scope"]) for b in keys if b["cmd"] == c and not b["gui"]])

# ---------------------------------------------------------------- Verso text
def esc(s):
    return re.sub(r"([\\*_`\[\]{}])", r"\\\1", s)
def kbd(label):
    # the {kbd} role's argument is its text; a backslash key is written `\\`, a backtick `` \` ``
    return "{kbd}[" + re.sub(r"([\\`\[\]])", r"\\\1", label) + "]"
SCOPE = {"editor": " (editor)", "sidebar": " (Explorer)", "any": "", "outside": " (outside the editor)"}
def keycell(ks):
    return ", ".join(kbd(k) + SCOPE.get(s, "") for k, s in ks) if ks else "—"
def ref(tag):
    if tag not in tags:
        return "—"
    return '{ref "' + tag + '"}[' + esc(tags[tag][0]) + "]"
def cell(text):
    return text if text else "—"

def table(header, rows):
    out = [":::table +header"]
    for r in [header] + rows:
        out.append("* * " + r[0])
        for c in r[1:]:
            out.append("  * " + c)
    out.append(":::")
    return "\n".join(out)

HEAD = """/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import VersoManual
import Manual.Meta

-- GENERATED by `bash scripts/docs-reference.sh` from IDEiL's command, menu and key registry
-- (`lake exe ideil-features`) and `manual/coverage.tsv`. Do not edit: regenerate.
-- `scripts/docs-coverage.sh` fails when this file is not current.

open Verso.Genre Manual
open IdeilManual
"""

visible = [c for c in commands if c["flags"] != "hidden"]
by_key = {c["key"]: c for c in commands}
menu_paths = {}
for m in menus:
    if m["target"] in by_key:
        menu_paths.setdefault(m["target"], []).append((m["menu"], m["title"], m["shell"]))
def menu_cell(k):
    ps = menu_paths.get(k, [])
    return ", ".join("{menu}[" + esc(a) + " ▸ " + esc(b) + "]" + (" (terminal)" if s == "tui" else "") for a, b, s in ps)

def grouped(items):
    groups = {}
    for c in items:
        t = section_of.get(c["key"])
        ch = tags[t][1] if t in tags else None
        groups.setdefault(ch, []).append(c)
    order = [ch for ch in chapter_order if ch in groups] + [ch for ch in groups if ch not in chapter_order]
    return [(ch, groups[ch]) for ch in order]

# ---------------------------------------------------------------- Key Reference
k = [HEAD, '#doc (Manual) "Key Reference" =>\n%%%\ntag := "key-reference"\n%%%\n']
k.append("""Every key binding of IDEiL, generated from the table the editor dispatches keys with, so it is
always complete. The *App* column shows the keys of IDEiL.app on macOS, as its menus and command
palette show them; the *Terminal* column the keys of the terminal editor `ideil`. A key marked
(editor) works only while the text has the focus, (Explorer) only in the file tree; every other
key works from any pane. Two keys separated by a space are a chord: press {kbd}[Cmd-K], release,
then press the second key.

The keys of the text itself (arrows, Home and End, Page Up and Page Down, with Shift to select) are
in {ref "moving-selecting"}[Moving and Selecting]; inside the find bar, the quick pick and the
other boxes the keys are explained with each of them. {menu}[Help ▸ Key Reference] shows this list
inside IDEiL.
""")
for ch, cs in grouped([c for c in visible if gui_keys(c["key"]) or tui_keys(c["key"])]):
    title = tags[ch][0] if ch in tags else "Other"
    k.append("# " + title + "\n%%%\ntag := \"keys-" + (ch or "other") + "\"\n%%%\n")
    rows = []
    for c in cs:
        g = gui_keys(c["key"])
        t = [] if c["flags"] == "gui" else tui_keys(c["key"])
        rows.append(["{cmd}[" + esc(c["title"]) + "]", keycell(g), keycell(t), ref(section_of.get(c["key"], ""))])
    k.append(table(["Command", "App", "Terminal", "See"], rows) + "\n")

# ---------------------------------------------------------------- Command Reference
d = [HEAD, '#doc (Manual) "Command Reference" =>\n%%%\ntag := "command-reference"\n%%%\n']
d.append("""Every command of IDEiL, generated from the editor's command list. Each one is in the command
palette ({kbd}[Cmd-Shift-P], or {kbd}[F1]) under the name shown here; the table also gives its place in
the menus and its keys (the *App* keys first, then the *Terminal* ones; the
{ref "key-reference"}[Key Reference] lists them by key). A command marked *app only* exists only
in IDEiL.app: zooming the font, web tabs and scrollbars need a window.

The menus are the macOS menu bar in the app and the {kbd}[≡] menu at the top left in the terminal;
both have the same entries, except that the terminal has no app-only commands and adds
{menu}[File ▸ Quit] and {menu}[View ▸ Redraw Screen].
""")
for ch, cs in grouped(visible):
    title = tags[ch][0] if ch in tags else "Other"
    d.append("# " + title + "\n%%%\ntag := \"commands-" + (ch or "other") + "\"\n%%%\n")
    rows = []
    for c in cs:
        g = keycell(gui_keys(c["key"]))
        t = "app only" if c["flags"] == "gui" else keycell(tui_keys(c["key"]))
        rows.append(["{cmd}[" + esc(c["title"]) + "]", cell(menu_cell(c["key"])), g, t,
                     ref(section_of.get(c["key"], ""))])
    d.append(table(["Command", "Menu", "App", "Terminal", "See"], rows) + "\n")

# the menus in order
d.append('# The Menus\n%%%\ntag := "menu-map"\n%%%\n')
d.append("""The menu bar of IDEiL.app from left to right, entry by entry (the terminal's {kbd}[≡] menu has the
same menus and entries, without the app-only ones).
""")
order = []
for m in menus:
    if m["menu"] not in order:
        order.append(m["menu"])
for name in order:
    es = [m for m in menus if m["menu"] == name]
    items = []
    for m in es:
        if m["target"] in by_key:
            txt = "{menu}[" + esc(m["title"]) + "]: {cmd}[" + esc(by_key[m["target"]]["title"]) + "]"
            if m["shell"] == "tui":
                txt += " (terminal only)"
        else:
            txt = "{menu}[" + esc(m["title"]) + "] (macOS)"
        items.append(txt)
    d.append(": " + esc(name) + "\n\n" + "\n".join("  * " + t for t in items) + "\n")

# lines of at most 100 codepoints (the manual's rule): break at a space outside code and role brackets
def breaks(s):
    out, tick, depth, i = [], False, 0, 0
    while i < len(s):
        c = s[i]
        if c == "\\":
            i += 2; continue
        if c == "`":
            tick = not tick
        elif not tick and c in "[{":
            depth += 1
        elif not tick and c in "]}":
            depth = max(0, depth - 1)
        elif c == " " and not tick and depth == 0:
            out.append(i)
        i += 1
    return out
def wrap(text):
    res = []
    for line in text.split("\n"):
        lead = re.match(r"^(\s*(?:\* \* |\* )?)", line).group(1)
        ind = " " * len(lead)
        while len(line) > 100:
            bs = [b for b in breaks(line) if len(lead) < b <= 100]
            if not bs:
                break
            res.append(line[:bs[-1]].rstrip()); line = ind + line[bs[-1] + 1:].lstrip()
        res.append(line)
    return "\n".join(res)
files = {"keys": wrap("\n".join(k).rstrip()) + "\n", "cmds": wrap("\n".join(d).rstrip()) + "\n"}
bad = 0
for name, text in files.items():
    p = OUT[name]
    old = open(p, encoding="utf-8").read() if os.path.exists(p) else None
    if check:
        if old != text:
            print(f"docs-reference: {os.path.relpath(p, ROOT)} is not current (run bash scripts/docs-reference.sh)")
            bad = 1
    elif old != text:
        open(p, "w", encoding="utf-8").write(text)
        print(f"docs-reference: wrote {os.path.relpath(p, ROOT)}")
missing = [c["key"] for c in visible if c["key"] not in section_of]
if missing:
    print("docs-reference: commands without a section in manual/coverage.tsv: " + " ".join(missing))
    bad = 1
sys.exit(bad)
PY
