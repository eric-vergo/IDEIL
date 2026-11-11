#!/usr/bin/env python3
"""Generate Ideil/UI/ThemeVsCode.lean: the VS Code colours of IDEiL's theme slots (round 5 V2).

Every value is read from the VS Code installed on this Mac (read-only):
  * the theme files of extensions/theme-defaults/themes (the `include` chain: 2026-dark.json ->
    dark_modern.json -> dark_plus.json -> dark_vs.json; colours of the theme itself win),
  * the colour registry defaults compiled into out/vs/workbench/workbench.desktop.main.js
    (`registerColor("key", {dark: …, light: …}, …)`, minified as `ue("key", …)`; references,
    transparent / darken / lighten / oneOf / ifDefinedThenElse / opaque are evaluated as VS Code's
    colorUtils does) and the git extension's contributed colours (extensions/git/package.json),
  * the TextMate token rules of the chain, matched like vscode-textmate (most specific selector
    wins, later rule on a tie, foreground and fontStyle resolved separately) against the Lean 4
    grammar's scopes (~/.vscode/extensions/leanprover.lean4-*/syntaxes/lean4.json) and the
    semantic token types' default scopes.

Usage:
  python3 -I scripts/gen-theme-vscode.py > Ideil/UI/ThemeVsCode.lean      (regenerate)
  python3 -I scripts/gen-theme-vscode.py --check                          (diff against the file)
  python3 -I scripts/gen-theme-vscode.py --contrast                       (contrast report)
Environment: VSCODE_APP (default /Applications/Visual Studio Code.app).
"""
import json
import os
import re
import sys

APP = os.environ.get("VSCODE_APP", "/Applications/Visual Studio Code.app")
RES = os.path.join(APP, "Contents/Resources/app")
THEMES = os.path.join(RES, "extensions/theme-defaults/themes")
BUNDLE = os.path.join(RES, "out/vs/workbench/workbench.desktop.main.js")
GIT_PKG = os.path.join(RES, "extensions/git/package.json")
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Ideil/UI/ThemeVsCode.lean")

# ---------------------------------------------------------------------------------------------
# Colours (VS Code's Color / RGBA / HSLA, src/vs/base/common/color.ts)


def round_half_up(x):
    """JavaScript's Math.round."""
    import math
    return math.floor(x + 0.5)


def round_float(n, d):
    k = 10 ** d
    return round_half_up(n * k) / k


class Col:
    def __init__(self, r, g, b, a=1.0):
        self.r = max(0, min(255, int(r)))
        self.g = max(0, min(255, int(g)))
        self.b = max(0, min(255, int(b)))
        self.a = round_float(max(0.0, min(1.0, a)), 3)

    @staticmethod
    def hex(s):
        s = s.lstrip("#")
        if len(s) in (3, 4):
            s = "".join(c * 2 for c in s)
        r, g, b = int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)
        a = int(s[6:8], 16) / 255 if len(s) == 8 else 1.0
        return Col(r, g, b, a)

    def css(self):
        h = "#%02X%02X%02X" % (self.r, self.g, self.b)
        if self.a != 1:
            h += "%02X" % round_half_up(self.a * 255)
        return h

    # HSLA round trip (color.ts)
    def hsla(self):
        r, g, b, a = self.r / 255, self.g / 255, self.b / 255, self.a
        mx, mn = max(r, g, b), min(r, g, b)
        h = s = 0.0
        l = (mn + mx) / 2
        ch = mx - mn
        if ch > 0:
            s = min(ch / (2 * l) if l <= 0.5 else ch / (2 - 2 * l), 1)
            if mx == r:
                h = (g - b) / ch + (6 if g < b else 0)
            elif mx == g:
                h = (b - r) / ch + 2
            else:
                h = (r - g) / ch + 4
            h *= 60
            h = round_half_up(h)
        return (max(0, min(360, int(h))), round_float(max(0, min(1, s)), 3),
                round_float(max(0, min(1, l)), 3), a)

    @staticmethod
    def of_hsla(h, s, l, a):
        h = max(0, min(360, int(h)))
        s = round_float(max(0, min(1, s)), 3)
        l = round_float(max(0, min(1, l)), 3)

        def hue2rgb(p, q, t):
            if t < 0:
                t += 1
            if t > 1:
                t -= 1
            if t < 1 / 6:
                return p + (q - p) * 6 * t
            if t < 1 / 2:
                return q
            if t < 2 / 3:
                return p + (q - p) * (2 / 3 - t) * 6
            return p
        if s == 0:
            r = g = b = l
        else:
            q = l * (1 + s) if l < 0.5 else l + s - l * s
            p = 2 * l - q
            r = hue2rgb(p, q, h / 360 + 1 / 3)
            g = hue2rgb(p, q, h / 360)
            b = hue2rgb(p, q, h / 360 - 1 / 3)
        return Col(round_half_up(r * 255), round_half_up(g * 255), round_half_up(b * 255), a)

    def darken(self, f):
        h, s, l, a = self.hsla()
        return Col.of_hsla(h, s, l - l * f, a)

    def lighten(self, f):
        h, s, l, a = self.hsla()
        return Col.of_hsla(h, s, l + l * f, a)

    def transparent(self, f):
        return Col(self.r, self.g, self.b, self.a * f)

    def opaque_on(self, bg):
        # Color.makeOpaque: blend onto an opaque background
        if self.a >= 1 or bg.a < 1:
            return self
        a = self.a
        return Col(bg.r - a * (bg.r - self.r), bg.g - a * (bg.g - self.g), bg.b - a * (bg.b - self.b), 1)


def blend_hex(fg_hex, base_hex):
    """IDEiL's pre-blend (ThemeVsCode.blend): `out = round((c·a + base·(255 − a)) / 255)` per
    channel with the alpha byte `a` as written; an opaque colour is returned as is."""
    s = fg_hex.lstrip("#")
    if len(s) != 8:
        return "#" + s[:6].upper()
    a = int(s[6:8], 16)
    b = base_hex.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c, k = int(s[i:i + 2], 16), int(b[i:i + 2], 16)
        out.append((c * a + k * (255 - a) + 127) // 255)
    return "#%02X%02X%02X" % tuple(out)

# ---------------------------------------------------------------------------------------------
# The registry (minified bundle)


class Registry:
    def __init__(self, path):
        self.src = open(path, encoding="utf-8").read()
        self.defaults = {}   # key -> expression text
        self.var_key = {}    # minified variable -> key
        for m in re.finditer(r'(?:([A-Za-z_$][\w$]*)=)?ue\("([A-Za-z0-9.\-]+)",', self.src):
            key = m.group(2)
            expr, _ = self.arg(m.end())
            if key not in self.defaults:
                self.defaults[key] = expr
            if m.group(1):
                self.var_key[m.group(1)] = key
        self.var_const = {}  # minified variable -> constant colour (`new Color(new RGBA(…))`)
        for m in re.finditer(r'[,; ]([A-Za-z_$][\w$]*)=new et\(new ki\((\d+),(\d+),(\d+),([\d.]+)\)\)', self.src):
            self.var_const.setdefault(m.group(1), tuple(float(x) for x in m.groups()[1:]))
        for m in re.finditer(r'"(terminal\.ansi[A-Za-z]+)":\{index:\d+,defaults:(\{[^}]*\})', self.src):
            self.defaults[m.group(1)] = m.group(2)
        for c in json.load(open(GIT_PKG))["contributes"]["colors"]:
            d = c["defaults"]
            self.defaults[c["id"]] = "{" + ",".join(
                f'{k}:{json.dumps(v) if v is not None else "null"}' for k, v in d.items()) + "}"

    def arg(self, i):
        """The JS expression from i to the next top-level ',' or ')'."""
        depth, j, s = 0, i, self.src
        while j < len(s):
            c = s[j]
            if c in "\"'`":
                q = c
                j += 1
                while s[j] != q:
                    j += 2 if s[j] == "\\" else 1
            elif c in "([{":
                depth += 1
            elif c in ")]}":
                if depth == 0:
                    break
                depth -= 1
            elif c == "," and depth == 0:
                break
            j += 1
        return s[i:j].strip(), j


class Expr:
    """A tiny parser for the registry's default expressions."""

    def __init__(self, text):
        self.t, self.i = text, 0

    def peek(self):
        while self.i < len(self.t) and self.t[self.i] == " ":
            self.i += 1
        return self.t[self.i] if self.i < len(self.t) else ""

    def eat(self, c):
        assert self.peek() == c, (self.t, self.i, c)
        self.i += 1

    def parse(self):
        c = self.peek()
        if c == "{":
            self.eat("{")
            d = {}
            while self.peek() != "}":
                m = re.match(r"[A-Za-z]+", self.t[self.i:])
                k = m.group(0)
                self.i += len(k)
                self.eat(":")
                d[k] = self.parse()
                if self.peek() == ",":
                    self.eat(",")
            self.eat("}")
            return ("obj", d)
        if c in "\"'":
            j = self.t.index(c, self.i + 1)
            v = self.t[self.i + 1:j]
            self.i = j + 1
            return self.postfix(("lit", v))
        m = re.match(r"-?\d*\.?\d+", self.t[self.i:])
        if m and (c.isdigit() or c in ".-"):
            self.i += len(m.group(0))
            return ("num", float(m.group(0)))
        m = re.match(r"[A-Za-z_$][\w$]*(?:\.[A-Za-z_$][\w$]*)*", self.t[self.i:])
        assert m, self.t[self.i:]
        name = m.group(0)
        self.i += len(name)
        if self.peek() == "(":
            self.eat("(")
            args = []
            while self.peek() != ")":
                args.append(self.parse())
                if self.peek() == ",":
                    self.eat(",")
            self.eat(")")
            head, _, meth = name.rpartition(".")
            if meth in ("transparent", "darken", "lighten") and head:
                return self.postfix(("method", meth, ("var", head), args))
            return self.postfix(("call", name, args))
        if name == "null":
            return ("null",)
        return self.postfix(("var", name))

    def postfix(self, e):
        while self.peek() == ".":
            self.eat(".")
            m = re.match(r"[A-Za-z_$][\w$]*", self.t[self.i:])
            self.i += len(m.group(0))
            self.eat("(")
            args = []
            while self.peek() != ")":
                args.append(self.parse())
                if self.peek() == ",":
                    self.eat(",")
            self.eat(")")
            e = ("method", m.group(0), e, args)
        return e


class Theme:
    def __init__(self, reg, top):
        self.reg = reg
        self.chain = self.load(top)
        self.name = self.chain[-1]["name"]
        self.kind = self.chain[-1].get("type") or ("light" if "light" in top else "dark")
        self.colors, self.where, self.rules = {}, {}, []
        for d in self.chain:
            for k, v in d.get("colors", {}).items():
                self.colors[k] = v
                self.where[k] = d["_file"]
            for r in d.get("tokenColors", []):
                sc = r.get("scope")
                if sc is None:
                    continue
                scs = sc if isinstance(sc, list) else [s.strip() for s in sc.split(",")]
                for s in scs:
                    self.rules.append((s.split(), r["settings"], d["_file"], s))

    def load(self, name):
        d = json.load(open(os.path.join(THEMES, name)))
        d["_file"] = name[:-5]
        return (self.load(d["include"][2:]) if "include" in d else []) + [d]

    # registry evaluation (colorUtils.resolveColorValue)
    def get(self, key, depth=0):
        """(Col or None, source) of a colour key in this theme."""
        if key in self.colors:
            return Col.hex(self.colors[key]), self.where[key]
        if key not in self.reg.defaults:
            raise KeyError(key)
        e = Expr(self.reg.defaults[key]).parse()
        if e[0] == "obj":
            e = e[1].get(self.kind, ("null",))
        return self.ev(e, depth), "reg"

    def ev(self, e, depth):
        k = e[0]
        if k == "null":
            return None
        if k == "lit":
            return Col.hex(e[1])
        if k == "var":
            n = e[1]
            named = {"et.white": Col(255, 255, 255), "et.black": Col(0, 0, 0),
                     "et.red": Col(255, 0, 0), "et.blue": Col(0, 0, 255), "et.green": Col(0, 255, 0),
                     "et.cyan": Col(0, 255, 255), "et.lightgrey": Col(211, 211, 211),
                     "et.transparent": Col(0, 0, 0, 0)}
            if n in named:
                return named[n]
            if n in self.reg.var_const:
                r, g, b, a = self.reg.var_const[n]
                return Col(r, g, b, a)
            if n in self.reg.var_key:
                return self.get(self.reg.var_key[n], depth + 1)[0]
            raise ValueError("unknown variable " + n)
        if k == "method":
            _, m, obj, args = e
            if obj == ("var", "et") and m == "fromHex":
                return Col.hex(args[0][1])
            c = self.ev(obj, depth)
            if c is None:
                return None
            f = args[0][1]
            return {"transparent": c.transparent, "darken": c.darken, "lighten": c.lighten}[m](f)
        if k == "call":
            _, fn, args = e
            if fn == "et.fromHex":
                return Col.hex(args[0][1])
            if fn in ("Mi", "th", "Sb"):
                c = self.ev(args[0], depth)
                if c is None:
                    return None
                return {"Mi": c.transparent, "th": c.darken, "Sb": c.lighten}[fn](args[1][1])
            if fn == "u0":
                for a in args:
                    c = self.ev(a, depth)
                    if c is not None:
                        return c
                return None
            if fn == "C_e":
                return self.ev(args[1] if self.ev(args[0], depth) is not None else args[2], depth)
            if fn == "eP":
                c, bg = self.ev(args[0], depth), self.ev(args[1], depth)
                return c.opaque_on(bg) if c and bg else c
            raise ValueError("unknown function " + fn)
        raise ValueError(e)

    # TextMate matching (vscode-textmate)
    def token(self, stack):
        def pm(sel, sc):
            return sc == sel or sc.startswith(sel + ".")

        def match(parts):
            if not pm(parts[-1], stack[-1]):
                return None
            i = len(stack) - 2
            for p in reversed(parts[:-1]):
                while i >= 0 and not pm(p, stack[i]):
                    i -= 1
                if i < 0:
                    return None
                i -= 1
            return (parts[-1].count(".") + 1, len(parts) - 1)
        cands = []
        for idx, (parts, st, f, s) in enumerate(self.rules):
            m = match(parts)
            if m:
                cands.append((m, idx, st, f, s))
        cands.sort(key=lambda c: (c[0], c[1]), reverse=True)
        fg = next(((c[2]["foreground"], f"{c[3]} `{c[4]}`") for c in cands if "foreground" in c[2]), None)
        fs = next((c[2]["fontStyle"] for c in cands if "fontStyle" in c[2]), "")
        return fg, fs

# ---------------------------------------------------------------------------------------------
# The mapping: slot -> (fg key, bg key, flags, base key for alpha, note)
#   a key "tm:<scopes>" is a TextMate token colour of the Lean scope stack <scopes>;
#   "=:<hex>" is an IDEiL-only value; "alpha:<key>:<AA>" is <key> at alpha AA (IDEiL-only roles);
#   "" is none (the terminal / editor default).

LEAN = "source.lean4 "
E, SB, P, W, ST, TB, TERM, MENU, QI, N, PK = ("editor.background", "sideBar.background",
    "panel.background", "editorWidget.background", "statusBar.background",
    "editorGroupHeader.tabsBackground", "terminal.background", "menu.background",
    "quickInput.background", "notifications.background", "peekViewEditor.background")

# (slot, fg key, bg key, flags, base, new-in-V2)
SLOTS = [
    # Editor
    ("editor", "editor.foreground", "editor.background", "", E, False),
    ("gutter", "editorLineNumber.foreground", "editorGutter.background", "", E, False),
    ("gutterCurrent", "editorLineNumber.activeForeground", "", "", E, False),
    ("currentLineBg", "", "editor.lineHighlightBackground", "", E, False),
    ("selection", "", "editor.selectionBackground", "", E, False),
    ("trailingWsBg", "", "alpha:errorForeground:40", "", E, False),
    ("bracketMatchBg", "", "editorBracketMatch.background", "", E, False),
    ("findMatchBg", "", "editor.findMatchHighlightBackground", "", E, False),
    ("findCurrentBg", "", "editor.findMatchBackground", "", E, False),
    ("abbrevFg", "textLink.foreground", "", "", E, False),
    ("indentGuide", "editorIndentGuide.background1", "", "", E, False),
    ("currentLineBorder", "editor.lineHighlightBorder", "", "", E, False),
    ("indentGuideActive", "editorIndentGuide.activeBackground1", "", "", E, True),
    ("bracketMatchBorder", "editorBracketMatch.border", "", "", E, True),
    ("selectionHighlightBg", "", "editor.selectionHighlightBackground", "", E, True),
    ("wordHighlightBg", "", "editor.wordHighlightBackground", "", E, True),
    ("inactiveSelectionBg", "", "editor.inactiveSelectionBackground", "", E, True),
    ("cursor", "editorCursor.foreground", "", "", E, True),
    ("whitespace", "editorWhitespace.foreground", "", "", E, True),
    ("hoverHighlightBg", "", "editor.hoverHighlightBackground", "", E, True),
    ("ruler", "editorRuler.foreground", "", "", E, True),
    ("codeLens", "editorCodeLens.foreground", "", "", E, True),
    ("linkActive", "editorLink.activeForeground", "", "", E, True),
    ("stickyScrollBg", "", "editorStickyScroll.background", "", E, True),
    # Tokens (Lean 4 grammar scopes)
    ("tokKeyword", "tm:keyword.other.lean4", "", "", E, False),
    ("tokHashCommand", "tm:keyword.other.lean4", "", "", E, False),
    ("tokComment", "tm:comment.line.double-dash.lean4", "", "", E, False),
    ("tokDocComment", "tm:comment.block.documentation.lean4", "", "", E, False),
    ("tokString", "tm:string.quoted.double.lean4", "", "", E, False),
    ("tokInterp", "tm:string.interpolated.lean4 keyword.other.lean4", "", "", E, False),
    ("tokChar", "tm:string.quoted.single.lean4", "", "", E, False),
    ("tokNumber", "tm:constant.numeric.lean4", "", "", E, False),
    ("tokAttribute", "tm:storage.modifier.lean4", "", "", E, False),
    ("tokSorry", "tm:invalid.illegal.lean4", "", "", E, False),
    ("tokSymbol", "", "", "", E, False),
    ("tokIdent", "", "", "", E, False),
    ("tokText", "", "", "", E, False),
    # Semantic (Lean's token types -> VS Code's default semantic token scopes)
    ("semFunction", "tm:entity.name.function", "", "", E, False),
    ("semVariable", "tm:variable.other.readwrite", "", "", E, False),
    ("semProperty", "tm:variable.other.property", "", "", E, False),
    # Chrome
    ("tabBar", "tab.inactiveForeground", "editorGroupHeader.tabsBackground", "", TB, False),
    ("tabActive", "tab.activeForeground", "tab.activeBackground", "", TB, False),
    ("tabActiveBg", "", "tab.activeBackground", "", TB, False),
    ("tabInactiveBg", "", "tab.inactiveBackground", "", TB, False),
    ("tabUnderline", "tab.activeBorderTop", "", "", TB, False),
    ("border", "panel.border", "", "", SB, False),
    ("borderLine", "sideBar.border", "", "", SB, False),
    ("borderActive", "focusBorder", "", "", SB, False),
    ("header", "sideBarSectionHeader.foreground", "sideBarSectionHeader.background", "bold", SB, False),
    ("dim", "descriptionForeground", "", "", SB, False),
    ("status", "statusBar.foreground", "statusBar.background", "", ST, False),
    ("confirm", "button.foreground", "button.background", "", ST, False),
    ("popup", "quickInput.foreground", "quickInput.background", "", E, False),
    ("popupSel", "quickInputList.focusForeground", "quickInputList.focusBackground", "", QI, False),
    ("promptBorder", "widget.border", "", "", QI, False),
    ("helpBorder", "widget.border", "", "", QI, False),
    ("commandBar", "commandCenter.foreground", "commandCenter.background", "", "titleBar.activeBackground", False),
    ("accent", "panelTitle.activeBorder", "", "", P, False),
    ("breadcrumbFg", "breadcrumb.foreground", "", "", "breadcrumb.background", False),
    ("success", "gitDecoration.addedResourceForeground", "", "", SB, False),
    ("sidebar", "", "sideBar.background", "", SB, False),
    ("sidebarFg", "sideBar.foreground", "", "", SB, True),
    ("sidebarTitle", "sideBarTitle.foreground", "", "", SB, True),
    ("sectionHeader", "sideBarSectionHeader.foreground", "sideBarSectionHeader.background", "bold", SB, True),
    ("sectionHeaderBorder", "sideBarSectionHeader.border", "", "", SB, True),
    ("activityBar", "activityBar.foreground", "activityBar.background", "", SB, True),
    ("activityBarInactiveFg", "activityBar.inactiveForeground", "", "", "activityBar.background", True),
    ("activityBarActiveBorder", "activityBar.activeBorder", "", "", "activityBar.background", True),
    ("activityBarActiveBg", "", "activityBar.activeBackground", "", "activityBar.background", True),
    ("activityBarBorder", "activityBar.border", "", "", "activityBar.background", True),
    ("badge", "activityBarBadge.foreground", "activityBarBadge.background", "", "activityBar.background", True),
    ("tabBorder", "tab.border", "", "", TB, True),
    ("tabBarBorder", "editorGroupHeader.tabsBorder", "editorGroupHeader.connectedTabsBackground", "", TB, True),  # V4: bg = the connected strip
    ("tabHover", "tab.hoverForeground", "tab.hoverBackground", "", TB, True),
    ("tabInactiveFg", "tab.inactiveForeground", "", "", TB, True),
    ("tabUnfocusedActiveFg", "tab.unfocusedActiveForeground", "", "", TB, True),
    ("breadcrumbBg", "", "breadcrumb.background", "", E, True),
    ("breadcrumbFocusFg", "breadcrumb.focusForeground", "", "", "breadcrumb.background", True),
    ("statusBarBorder", "statusBar.border", "", "", ST, True),
    ("statusItemHoverBg", "", "statusBarItem.hoverBackground", "", ST, True),
    ("statusItemProminent", "statusBarItem.prominentForeground", "statusBarItem.prominentBackground", "", ST, True),
    ("statusItemError", "statusBarItem.errorForeground", "statusBarItem.errorBackground", "", ST, True),
    ("statusItemWarning", "statusBarItem.warningForeground", "statusBarItem.warningBackground", "", ST, True),
    ("scrollbarSliderBg", "", "scrollbarSlider.background", "", E, True),
    ("scrollbarSliderHoverBg", "", "scrollbarSlider.hoverBackground", "", E, True),
    ("scrollbarSliderActiveBg", "", "scrollbarSlider.activeBackground", "", E, True),
    ("scrollbarShadow", "scrollbar.shadow", "", "", E, True),
    ("focusBorder", "focusBorder", "", "", SB, True),
    ("widget", "editorWidget.foreground", "editorWidget.background", "", E, True),
    ("widgetBorder", "widget.border", "", "", W, True),
    ("widgetShadow", "widget.shadow", "", "", E, True),
    ("input", "input.foreground", "input.background", "", SB, True),
    ("inputBorder", "input.border", "", "", SB, True),
    ("inputPlaceholder", "input.placeholderForeground", "", "", "input.background", True),
    ("dropdown", "dropdown.foreground", "dropdown.background", "", SB, True),
    ("dropdownBorder", "dropdown.border", "", "", SB, True),
    ("button", "button.foreground", "button.background", "", SB, True),
    ("buttonHoverBg", "", "button.hoverBackground", "", SB, True),
    ("buttonBorder", "button.border", "", "", SB, True),
    ("buttonSecondary", "button.secondaryForeground", "button.secondaryBackground", "", SB, True),
    ("listActiveSel", "list.activeSelectionForeground", "list.activeSelectionBackground", "", SB, True),
    ("listInactiveSel", "list.inactiveSelectionForeground", "list.inactiveSelectionBackground", "", SB, True),
    ("listHover", "list.hoverForeground", "list.hoverBackground", "", SB, True),
    ("listFocusOutline", "list.focusOutline", "", "", SB, True),
    ("listHighlight", "list.highlightForeground", "", "", SB, True),
    ("menu", "menu.foreground", "menu.background", "", E, True),
    ("menuSel", "menu.selectionForeground", "menu.selectionBackground", "", MENU, True),
    ("menuBorder", "menu.border", "", "", MENU, True),
    ("menuSeparator", "menu.separatorBackground", "", "", MENU, True),
    ("suggest", "editorSuggestWidget.foreground", "editorSuggestWidget.background", "", E, True),
    ("suggestSelBg", "", "editorSuggestWidget.selectedBackground", "", "editorSuggestWidget.background", True),
    ("suggestBorder", "editorSuggestWidget.border", "", "", "editorSuggestWidget.background", True),
    ("suggestHighlight", "editorSuggestWidget.highlightForeground", "", "", "editorSuggestWidget.background", True),
    ("hover", "editorHoverWidget.foreground", "editorHoverWidget.background", "", E, True),
    ("hoverBorder", "editorHoverWidget.border", "", "", "editorHoverWidget.background", True),
    ("notification", "notifications.foreground", "notifications.background", "", E, True),
    ("notificationBorder", "notificationToast.border", "", "", N, True),
    ("notificationHeader", "notificationCenterHeader.foreground", "notificationCenterHeader.background", "", N, True),
    ("peekBorder", "peekView.border", "", "", E, True),
    ("peekTitle", "peekViewTitleLabel.foreground", "peekViewTitle.background", "", E, True),
    ("peekEditorBg", "", "peekViewEditor.background", "", E, True),
    ("peekResult", "peekViewResult.fileForeground", "peekViewResult.background", "", E, True),
    ("peekMatchBg", "", "peekViewEditor.matchHighlightBackground", "", PK, True),
    ("titleBar", "titleBar.activeForeground", "titleBar.activeBackground", "", E, True),
    ("titleBarBorder", "titleBar.border", "", "", "titleBar.activeBackground", True),
    ("commandBarBorder", "commandCenter.border", "", "", "titleBar.activeBackground", True),
    ("editorGroupBorder", "editorGroup.border", "", "", E, True),
    ("iconFg", "icon.foreground", "", "", SB, True),
    ("toolbarHoverBg", "", "toolbar.hoverBackground", "", SB, True),
    ("sashHover", "sash.hoverBorder", "", "", SB, True),
    ("pickerGroup", "pickerGroup.foreground", "", "", QI, True),
    ("pickerGroupBorder", "pickerGroup.border", "", "", QI, True),
    # Infoview (the Lean infoview is drawn with the editor's colours)
    # round 5 V6: the names, the turnstile and the case labels in the Lean 4 extension's colours
    # (`lean4.infoView.*`, the infoview's `.goal-hyp` / `.goal-vdash` / `.goal-case` CSS)
    ("infoGoal", "editor.foreground", "", "", E, False),
    ("infoHyp", "lean4:lean4.infoView.hypothesisName", "", "", E, False),
    ("infoTurnstile", "lean4:lean4.infoView.turnstile", "", "", E, False),
    ("infoCase", "lean4:lean4.infoView.caseLabel", "", "", E, False),
    ("infoStale", "disabledForeground", "", "", E, False),
    # Panel
    ("panelHeader", "panelTitle.activeForeground", "panel.background", "", P, False),
    ("panelSel", "list.activeSelectionForeground", "list.activeSelectionBackground", "", P, False),
    ("panelError", "errorForeground", "", "", P, False),
    ("panelEdge", "panelTitle.activeBorder", "", "", P, False),
    ("findEdge", "editorWidget.border", "", "", W, False),
    ("progress", "progressBar.background", "", "", E, False),
    ("panel", "foreground", "panel.background", "", P, True),
    ("panelBorder", "panel.border", "", "", P, True),
    ("panelTitleInactive", "panelTitle.inactiveForeground", "", "", P, True),
    # Diagnostics
    ("diagError", "editorError.foreground", "", "underline", E, False),
    ("diagWarning", "editorWarning.foreground", "", "underline", E, False),
    ("diagInfo", "editorInfo.foreground", "", "underline", E, False),
    ("msgError", "errorForeground", "", "", ST, False),
    ("msgWarning", "list.warningForeground", "", "", ST, False),
    ("msgInfo", "notificationsInfoIcon.foreground", "", "", ST, False),
    ("lensError", "editorError.foreground", "", "italic", E, False),
    ("lensWarning", "editorWarning.foreground", "", "italic", E, False),
    ("lensInfo", "editorInfo.foreground", "", "italic", E, False),
    ("diagHint", "editorHint.foreground", "", "", E, True),
    # Git
    ("gitAdded", "editorGutter.addedBackground", "", "", E, False),
    ("gitModified", "editorGutter.modifiedBackground", "", "", E, False),
    ("gitDeleted", "editorGutter.deletedBackground", "", "", E, False),
    ("diffAddedBg", "", "diffEditor.insertedLineBackground", "", E, False),
    ("diffRemovedBg", "", "diffEditor.removedLineBackground", "", E, False),
    ("diffAddedTextBg", "", "diffEditor.insertedTextBackground", "", E, True),
    ("diffRemovedTextBg", "", "diffEditor.removedTextBackground", "", E, True),
    ("gitTreeAdded", "gitDecoration.addedResourceForeground", "", "", SB, True),
    ("gitTreeModified", "gitDecoration.modifiedResourceForeground", "", "", SB, True),
    ("gitTreeDeleted", "gitDecoration.deletedResourceForeground", "", "", SB, True),
    ("gitTreeUntracked", "gitDecoration.untrackedResourceForeground", "", "", SB, True),
    ("gitTreeIgnored", "gitDecoration.ignoredResourceForeground", "", "", SB, True),
    ("gitTreeConflict", "gitDecoration.conflictingResourceForeground", "", "", SB, True),
    # Terminal
    ("terminal", "terminal.foreground", "terminal.background", "", P, True),
    ("terminalCursor", "terminalCursor.foreground", "", "", TERM, True),
    ("terminalSelectionBg", "", "terminal.selectionBackground", "", TERM, True),
] + [(f"ansi{n}", f"terminal.ansi{n}", "", "", TERM, True) for n in
     ["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White", "BrightBlack",
      "BrightRed", "BrightGreen", "BrightYellow", "BrightBlue", "BrightMagenta", "BrightCyan",
      "BrightWhite"]]

PRESETS = [("dark2026", "2026-dark.json"), ("darkModern", "dark_modern.json"),
           ("light2026", "2026-light.json"), ("darkPlusVs", "dark_plus.json"),
           ("lightPlusVs", "light_plus.json")]

# IDEiL fallbacks when VS Code has no colour at all (null: "not drawn") for a key in a theme
NULL_FALLBACK = {
    "terminal.background": "panel.background",
    "terminalCursor.foreground": "terminal.foreground",
    "editorGutter.background": "editor.background",
    "breadcrumb.background": "editor.background",
    "sideBarSectionHeader.background": "sideBar.background",
    "commandCenter.background": "titleBar.activeBackground",
}


def resolve(th, key):
    """(hex, source) of a mapping key; ("", "") for none."""
    if not key:
        return "", ""
    if key.startswith("tm:"):
        stack = (LEAN + key[3:]).split()
        fg, _ = th.token(stack)
        if fg is None:
            c, src = th.get("editor.foreground")
            return c.css(), "editor.foreground (" + src + ")"
        return Col.hex(fg[0]).css(), "tm " + fg[1]
    if key.startswith("lean4:"):
        # round 5 V6: a colour the Lean 4 extension contributes (`contributes.colors`, its
        # `dark` / `light` default; a default naming another key is that key's colour)
        ext = sorted(d for d in os.listdir(os.path.expanduser("~/.vscode/extensions"))
                     if d.startswith("leanprover.lean4-"))
        pkg = json.load(open(os.path.join(os.path.expanduser("~/.vscode/extensions"), ext[-1], "package.json")))
        for c in pkg["contributes"].get("colors", []):
            if c["id"] == key[6:]:
                v = c["defaults"]["light" if th.kind == "light" else "dark"]
                if v.startswith("#"):
                    return v.upper(), "lean4 " + key[6:]
                h, s2 = resolve(th, v)
                return h, f"lean4 {key[6:]} -> {v}: {s2}"
        return "", "null"
    if key.startswith("alpha:"):
        _, k, aa = key.split(":")
        c, src = th.get(k)
        return c.css()[:7] + aa, f"{k} ({src}) at alpha {aa}"
    c, src = th.get(key)
    if c is None and key in NULL_FALLBACK:
        h, s2 = resolve(th, NULL_FALLBACK[key])
        return h, f"null -> {NULL_FALLBACK[key]}: {s2}"
    if c is None:
        return "", "null"
    return c.css(), src


def flags_of(th, key, flags):
    fl = set(flags.split()) if flags else set()
    if key.startswith("tm:"):
        _, fs = th.token((LEAN + key[3:]).split())
        fl |= {f for f in fs.split() if f in ("bold", "italic", "underline")}
    return " ".join(sorted(fl))


def rows_for(th):
    out = []
    for slot, fk, bk, flags, base, new in SLOTS:
        fg, fsrc = resolve(th, fk)
        bg, bsrc = resolve(th, bk)
        basehex, _ = resolve(th, base)
        if len(basehex) == 9:
            basehex = blend_hex(basehex, resolve(th, E)[0])
        out.append(dict(slot=slot, fgKey=fk, fg=fg, fgSrc=fsrc, bgKey=bk, bg=bg, bgSrc=bsrc,
                        flags=flags_of(th, fk, flags), base=basehex[:7], new=new,
                        fgOut=blend_hex(fg, basehex) if fg else "",
                        bgOut=blend_hex(bg, basehex) if bg else ""))
    return out


def lean_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def emit(reg):
    vs_version = json.load(open(os.path.join(RES, "package.json")))["version"]
    lean_ext = sorted(d for d in os.listdir(os.path.expanduser("~/.vscode/extensions"))
                      if d.startswith("leanprover.lean4-"))
    o = []
    o.append("import Ideil.UI.ThemeSlot\n")
    o.append("/-!\n# VS Code colours of the theme slots (round 5 V2)\n")
    o.append("GENERATED by `scripts/gen-theme-vscode.py` from VS Code " + vs_version +
             " (`extensions/theme-defaults/themes`, the colour registry in")
    o.append("`out/vs/workbench/workbench.desktop.main.js`, `extensions/git/package.json`) and the Lean 4")
    o.append("extension's grammar (" + (lean_ext[-1] if lean_ext else "?") + "). Do not edit by hand:")
    o.append("regenerate, and `--check` it against the installed VS Code.\n")
    o.append("One row per slot and preset: the VS Code key (or `tm:<scope>` for a TextMate token colour")
    o.append("of the Lean grammar), the value as VS Code writes it (`#RRGGBB` or `#RRGGBBAA`), where it")
    o.append("came from (the theme file, `reg` = the colour registry default, `tm …` = the winning token")
    o.append("rule), the base the alpha colours are blended onto and the blended values (`fgOut`/`bgOut`,")
    o.append("what the preset uses: `ThemeVsCode.blend`). `docs/THEMES.md`'s Dark 2026 table is")
    o.append("`ThemeVsCode.markdown dark2026Rows` (unit-checked).\n-/\n")
    o.append("namespace Ideil.UI.ThemeVsCode\n")
    o.append("structure Row where\n  slot : ThemeSlot\n  fgKey : String := \"\"\n  fg : String := \"\"\n"
             "  fgSrc : String := \"\"\n  bgKey : String := \"\"\n  bg : String := \"\"\n"
             "  bgSrc : String := \"\"\n  flags : String := \"\"\n  base : String := \"\"\n"
             "  fgOut : String := \"\"\n  bgOut : String := \"\"\n  /-- A slot added in round 5 V2. -/\n"
             "  new : Bool := false\nderiving Repr, BEq, Inhabited\n")
    o.append("def vsCodeVersion : String := " + lean_str(vs_version) + "\n")
    for name, f in PRESETS:
        th = Theme(reg, f)
        o.append(f"/-- `{f}` ({th.name}). -/")
        o.append(f"def {name}Rows : Array Row := #[")
        rows = rows_for(th)
        for i, r in enumerate(rows):
            fields = [f"slot := .{r['slot']}"]
            for k in ("fgKey", "fg", "fgSrc", "bgKey", "bg", "bgSrc", "flags", "base", "fgOut", "bgOut"):
                if r[k]:
                    fields.append(f"{k} := {lean_str(r[k])}")
            if r["new"]:
                fields.append("new := true")
            o.append("  { " + ", ".join(fields) + " }" + ("," if i + 1 < len(rows) else "]"))
        o.append("")
    o.append("end Ideil.UI.ThemeVsCode")
    return "\n".join(o) + "\n"


def lum(h):
    def ch(c):
        c = c / 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    h = h.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)


def main():
    if "--check" in sys.argv and not os.path.exists(BUNDLE):
        print("gen-theme-vscode: SKIP (no VS Code at " + APP + ")")
        return
    reg = Registry(BUNDLE)
    if "--check" in sys.argv:
        new = emit(reg)
        old = open(OUT, encoding="utf-8").read()
        if new != old:
            import difflib
            sys.stdout.writelines(difflib.unified_diff(old.splitlines(True), new.splitlines(True), OUT, "regenerated"))
            sys.exit("gen-theme-vscode: Ideil/UI/ThemeVsCode.lean differs from the installed VS Code")
        print("gen-theme-vscode: OK (Ideil/UI/ThemeVsCode.lean matches VS Code)")
        return
    if "--contrast" in sys.argv:
        th = Theme(reg, sys.argv[-1] if sys.argv[-1].endswith(".json") else "2026-dark.json")
        for r in rows_for(th):
            if r["fgOut"]:
                bg = r["bgOut"] or r["base"]
                a, b = lum(r["fgOut"]), lum(bg)
                print(f"{r['slot']:24s} {r['fgOut']} on {bg}  {(max(a, b) + .05) / (min(a, b) + .05):5.2f}")
        return
    if "--dump" in sys.argv:
        th = Theme(reg, sys.argv[-1])
        for r in rows_for(th):
            print(f"{r['slot']:24s} fg {r['fg']:10s} [{r['fgSrc']}]  bg {r['bg']:10s} [{r['bgSrc']}] {r['flags']}")
        return
    sys.stdout.write(emit(reg))


if __name__ == "__main__":
    main()
