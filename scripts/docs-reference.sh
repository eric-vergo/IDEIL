#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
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
# the shared ones, with the dump's macOS label, `KeyMap.appLabel`; `Alt` written `Option`) and as the
# terminal shows them (`KeyMap.tuiKeysFor`).
# Environment: LAKE (default "${ELAN_HOME:-$HOME/.elan}/bin/lake").
# Exit status: 0 when written (or current under --check), 1 on a failed build or dump or a stale
# file.
# Shell, not Lean: it builds the dump with lake and feeds it to an embedded python3 that writes the
# chapters; the generator must run when the Lean sources it documents are fresh from the build.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
lake="${LAKE:-${ELAN_HOME:-$HOME/.elan}/bin/lake}"
"$lake" build --wfail ideil-features >/dev/null 2>&1 \
  || { "$lake" build --wfail ideil-features 2>&1 | tail -20; echo "docs-reference: FAIL (build)"; exit 1; }
dump="$(mktemp "${TMPDIR:-/tmp}"/ideil-docs-ref.XXXXXX)"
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
        keys.append({"label": f[1], "cmd": f[2], "scope": f[3], "gui": f[4] == "gui", "app": f[5], "tui": f[6] == "tui"})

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
def mac(label):
    return label.replace("Alt-", "Option-")
def dedup(xs):
    out = []
    for x in xs:
        if x not in out:
            out.append(x)
    return out
# The app's keys are the dump's app labels (`KeyMap.appLabel`: `Ctrl-` written `Cmd-` except for the
# keys macOS keeps and the Control-key rows; `-` for a binding the macOS app does not have, where its
# text keys or Option's composed characters take the key), the app's own bindings first.
def gui_keys(c):
    bs = [b for b in keys if b["cmd"] == c and b["app"] != "-"]
    return dedup([(mac(b["app"]), b["scope"]) for b in [b for b in bs if b["gui"]] + [b for b in bs if not b["gui"]]])
def tui_keys(c):
    return dedup([(b["label"], b["scope"]) for b in keys if b["cmd"] == c and b["tui"]])

# ---------------------------------------------------------------- Verso text
def esc(s):
    return re.sub(r"([\\*_`\[\]{}])", r"\\\1", s)
def kbd(label):
    # the {kbd} role's argument is its text; a backslash key is written `\\`, a backtick `` \` ``
    return "{kbd}[" + re.sub(r"([\\`\[\]])", r"\\\1", label) + "]"
SCOPE = {"editor": " (editor)", "sidebar": " (Explorer)", "any": ""}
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
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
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
k = [HEAD, '#doc (Manual) "Key Reference" =>\n%%%\ntag := "key-reference"\nhtmlSplit := .never\n%%%\n']
k.append("""This chapter lists each command key of IDEiL. A script generates it from the table that the
editor uses to dispatch keys. Thus the tables cannot drift from the code. The *App* column shows
the keys of IDEiL.app on macOS, as its menus and command palette show them. These are the default
keys of VS Code for Mac wherever IDEiL has the command. A VS Code key whose command IDEiL does not
have does nothing. The *Terminal* column shows the keys of the terminal editor `ideil`.

A key marked (editor) works only while the text has the focus. A key marked (Explorer) works only
in the file tree. All other keys work from all panes. Two keys with a space between them are a
chord: press {kbd}[Cmd-K], release it, and then press the second key.

These keys are not in the tables:

* The keys of the text itself: arrows, Home and End, Page Up and Page Down, with Shift to select.
  In the app, also {kbd}[Cmd-Left], {kbd}[Cmd-Right] and the other text keys. See
  {ref "moving-selecting"}[Moving and Selecting].
* The tab keys {kbd}[Ctrl-1] to {kbd}[Ctrl-9] in the app and {kbd}[Alt-1] to {kbd}[Alt-9] in the
  terminal. See {ref "tabs"}[Tabs].
* The keys in the find bar, the quick pick and the other boxes. The description of each box
  explains its keys.

{menu}[Help ▸ Key Reference] shows this list in IDEiL.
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
d = [HEAD, '#doc (Manual) "Command Reference" =>\n%%%\ntag := "command-reference"\nhtmlSplit := .never\n%%%\n']
d.append("""This chapter lists each command of IDEiL. A script generates it from the command list of the
editor. Each command is in the command palette ({kbd}[Cmd-Shift-P], or {kbd}[F1]) under the name
shown here. The table also gives its place in the menus and its keys: the *App* keys first, then
the *Terminal* keys. The {ref "key-reference"}[Key Reference] lists them by key. A command marked
*app only* exists only in IDEiL.app, because the font zoom, web tabs and scrollbars need a window.

The menus are the macOS menu bar in the app and the {kbd}[≡] menu at the top left in the terminal.
The two have the same entries, but the terminal has no app-only commands. It also adds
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
d.append("""This section shows the menu bar of IDEiL.app from left to right, entry by entry. The {kbd}[≡]
menu of the terminal has the same menus and entries, without the app-only entries.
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
