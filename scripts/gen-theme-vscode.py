#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Build-time generator for Ideil/UI/ThemeVsCode.lean: the VS Code colours of IDEiL's theme slots.

A developer tool, never shipped in the app, run by hand and by scripts/qa.sh (stage `theme-sync`).
Python because it reads third-party formats (VS Code's theme JSON, the minified workbench JavaScript
bundle and extension manifests) with regular expressions and the standard library, with no build
step, and writes a Lean source file.

The Lean file also holds the slot mapping itself (`keyMap`: keys, flags, the surface, the token
fallbacks of TOKEN_FALLBACK; `nullFallbacks`), which IDEiL's VS Code theme import and export
(Ideil/Project/ThemeImport.lean) read and write theme files with.

Two halves:

* The product is generated from a vendored snapshot, `vendor/vscode-theme/vscode-<version>.json`
  (PRODUCT below): per preset, the value and source of every VS Code key the slot mapping uses.
  `--check` regenerates the Lean file from it and diffs. It does not read the installed VS Code,
  so a VS Code auto-update changes neither the product nor the gate.
* The extractor reads an installed VS Code (read-only) and writes a snapshot of the same shape:
    - the theme files of extensions/theme-defaults/themes (the `include` chain: 2026-dark.json ->
      dark_modern.json -> dark_plus.json -> dark_vs.json; colours of the theme itself win),
    - the colour registry defaults compiled into out/vs/workbench/workbench.desktop.main.js
      (`registerColor("key", {dark: …, light: …}, …)`; references, transparent / darken / lighten /
      oneOf / ifDefinedThenElse / opaque / opacity / mix are evaluated as VS Code's colorUtils does)
      and the git extension's contributed colours (extensions/git/package.json),
    - the TextMate token rules of the chain, matched like vscode-textmate (most specific selector
      wins, later rule on a tie, foreground and fontStyle resolved separately) against the Lean 4
      grammar's scopes and the semantic token types' default scopes,
    - the Lean 4 extension's contributed colours (~/.vscode/extensions/leanprover.lean4-*).
  The bundle is minified and its identifiers change between releases (1.146.0 renamed the Color
  class `et` -> `nt` and every helper). Names are therefore found structurally (class `Minified`):
  registerColor is the function called as `X("editor.background", …)`, the Color class the one
  with `X.fromHex("#…")`, its constants from its `static{this.white=new s(new R(255,255,255,1))}`
  blocks, the transform helpers from their bodies (`function X(a,b){return{op:N,value:a,
  factor:b}}`) and the meaning of each `op` from the evaluator's `switch` (`case N:return
  …?.darken(….factor)`) or the node's fields. Anything not recognised stops with an
  `ExtractError` naming the key and the construct.

Usage:
  python3 -I scripts/gen-theme-vscode.py                 Lean file from the product snapshot (stdout)
  python3 -I scripts/gen-theme-vscode.py --check         gate: the Lean file matches the product snapshot
  python3 -I scripts/gen-theme-vscode.py --self-test     the extractor on tests/fixtures/theme-vscode
                                                         (qa.sh stage theme-sync: --check --self-test)
  python3 -I scripts/gen-theme-vscode.py --diff-installed   extract the installed VS Code, report the
                                                         slot changes against the product (no write)
  python3 -I scripts/gen-theme-vscode.py --refresh       extract the installed VS Code into
                                                         vendor/vscode-theme/vscode-<version>.json
                                                         and report (the product stays on PRODUCT)
  python3 -I scripts/gen-theme-vscode.py --diff A.json B.json   slot changes between two snapshots
  python3 -I scripts/gen-theme-vscode.py --contrast|--dump [--snapshot F] [<preset or theme file>]
  python3 -I scripts/gen-theme-vscode.py --from-lean <ThemeVsCode.lean>   a snapshot rebuilt from a
                                                         generated Lean file

Environment: VSCODE_APP (default /Applications/Visual Studio Code.app), VSCODE_EXTENSIONS (default
~/.vscode/extensions). To move the product to another snapshot: set PRODUCT, regenerate, regenerate
the goldens.
"""
import datetime
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Ideil/UI/ThemeVsCode.lean")
SNAPDIR = os.path.join(ROOT, "vendor/vscode-theme")
# The snapshot the product is generated from. Changing it changes the product's colours.
PRODUCT = os.path.join(SNAPDIR, "vscode-1.146.0.json")
FIXTURE = os.path.join(ROOT, "tests/fixtures/theme-vscode")
SCHEMA = 1


class ExtractError(Exception):
    """The installed VS Code has a shape the extractor does not know (a clear message, no traceback)."""


# ---------------------------------------------------------------------------------------------
# Colours (VS Code's Color / RGBA / HSLA, src/vs/base/common/color.ts)


def round_half_up(x):
    """JavaScript's Math.round."""
    import math
    return math.floor(x + 0.5)


def round_float(n, d):
    """`n` rounded half up to `d` decimal places (JavaScript semantics)."""
    k = 10 ** d
    return round_half_up(n * k) / k


class Col:
    def __init__(self, r, g, b, a=1.0):
        """Colour with channels `r`, `g`, `b` (truncated to integers, clamped to 0-255) and alpha
        `a` (clamped to 0-1, rounded to three places).
        """
        self.r = max(0, min(255, int(r)))
        self.g = max(0, min(255, int(g)))
        self.b = max(0, min(255, int(b)))
        self.a = round_float(max(0.0, min(1.0, a)), 3)

    @staticmethod
    def hex(s):
        """Parse a `#RGB`, `#RGBA`, `#RRGGBB` or `#RRGGBBAA` string into a Col."""
        s = s.lstrip("#")
        if len(s) in (3, 4):
            s = "".join(c * 2 for c in s)
        r, g, b = int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)
        a = int(s[6:8], 16) / 255 if len(s) == 8 else 1.0
        return Col(r, g, b, a)

    def css(self):
        """The colour as upper-case `#RRGGBB`, with an `AA` alpha byte appended when the alpha is
        not 1.
        """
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
        """The Col for hue `h` (degrees), saturation `s`, lightness `l` (both 0-1) and alpha `a`."""
        h = max(0, min(360, int(h)))
        s = round_float(max(0, min(1, s)), 3)
        l = round_float(max(0, min(1, l)), 3)

        def hue2rgb(p, q, t):
            """One colour channel (0-1) from the HSL helper values `p` and `q` and the shifted hue
            fraction `t`.
            """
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
        """This colour with its HSL lightness reduced by the fraction `f` of itself."""
        h, s, l, a = self.hsla()
        return Col.of_hsla(h, s, l - l * f, a)

    def lighten(self, f):
        """This colour with its HSL lightness increased by the fraction `f` of itself."""
        h, s, l, a = self.hsla()
        return Col.of_hsla(h, s, l + l * f, a)

    def transparent(self, f):
        """This colour with its alpha multiplied by `f`."""
        return Col(self.r, self.g, self.b, self.a * f)

    def with_opacity(self, o):
        """This colour with its alpha replaced by `o`."""
        return Col(self.r, self.g, self.b, o)

    def mix(self, other, ratio):
        """This colour mixed toward `other` by `ratio` (clamped to 0-1), channel and alpha alike."""
        # Color.mix: per channel a + (b - a)·ratio, alpha likewise (RGBA truncates the channels)
        t = min(max(ratio, 0), 1)
        return Col(self.r + (other.r - self.r) * t, self.g + (other.g - self.g) * t,
                   self.b + (other.b - self.b) * t, self.a + (other.a - self.a) * t)

    def opaque_on(self, bg):
        """This colour blended onto the opaque background `bg`; unchanged when already opaque or
        when `bg` is not opaque.
        """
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
# The registry (minified bundle), with the minified names resolved structurally


ID = r"[A-Za-z_$][\w$]*"
# a few keys every VS Code registers; registerColor is the function they are passed to
ANCHOR_KEYS = ("foreground", "focusBorder", "editor.background", "editor.foreground", "widget.shadow")
BUNDLE_REL = "Contents/Resources/app/out/vs/workbench/workbench.desktop.main.js"


class Minified:
    """The minified names of one bundle: registerColor, the Color / RGBA classes and their
    constants, the transform helpers and the op numbers of the evaluator."""

    def __init__(self, src, where):
        """Find the minified names in the bundle text `src` (`where` names the file in error
        messages): registerColor, the Color and RGBA classes, the Color constants, the evaluator's
        op numbers and the transform helpers; raises ExtractError for what is missing.
        """
        votes = {}
        for k in ANCHOR_KEYS:
            for m in re.finditer(r'(?<![\w$.])(' + ID + r')\(' + re.escape(json.dumps(k)) + r',', src):
                votes[m.group(1)] = votes.get(m.group(1), 0) + 1
        best = sorted(votes.items(), key=lambda kv: -kv[1])
        if not best or best[0][1] < 3:
            raise ExtractError(f"{where}: registerColor not found (no function called with at least 3 of "
                               f"{', '.join(ANCHOR_KEYS)} as its first argument; candidates {best[:3]})")
        self.register = best[0][0]
        counts = {}
        for m in re.finditer(r'(?<![\w$.])(' + ID + r')\.fromHex\("#', src):
            counts[m.group(1)] = counts.get(m.group(1), 0) + 1
        if not counts:
            raise ExtractError(f"{where}: the Color class not found (no `X.fromHex(\"#…\")`)")
        self.color = max(counts.items(), key=lambda kv: kv[1])[0]
        # Color's constants: static{this.white=new s(new RGBA(255,255,255,1))}
        self.named = {}
        self.rgba = None
        for m in re.finditer(r'static\{this\.([a-z]+)=new ' + ID + r'\(new (' + ID +
                             r')\((\d+),(\d+),(\d+),([\d.]+)\)\)\}', src):
            self.named.setdefault(m.group(1), tuple(float(x) for x in m.groups()[2:]))
            self.rgba = self.rgba or m.group(2)
        for need in ("white", "black", "transparent"):
            if need not in self.named:
                raise ExtractError(f"{where}: Color.{need} not found (no `static{{this.{need}=new s(new "
                                   f"RGBA(…))}}` block)")
        # the evaluator's switch: which op is which method
        self.op = {}
        for m in re.finditer(r'case (\d+):(?:\{let ' + ID + r'=)?(?:return )?' + ID + r'\(' + ID +
                             r'\.(?:value|color),' + ID + r'\)\?\.(darken|lighten|transparent|rgba)\b', src):
            self.op.setdefault(int(m.group(1)),
                               {"darken": "darken", "lighten": "lighten", "transparent": "transparent",
                                "rgba": "opacity"}[m.group(2)])
        for m in re.finditer(r'case (\d+):\{let ' + ID + r'=' + ID + r'\(' + ID + r'\.color,[^}]{0,120}?\.mix\(', src):
            self.op.setdefault(int(m.group(1)), "mix")
        for m in re.finditer(r'case (\d+):\{let ' + ID + r'=' + ID + r'\(' + ID + r'\.background,[^}]{0,80}?makeOpaque', src):
            self.op.setdefault(int(m.group(1)), "opaque")
        for sem in ("darken", "lighten", "transparent"):
            if sem not in self.op.values():
                raise ExtractError(f"{where}: the colour evaluator's `case N:return …?.{sem}(….factor)` not found")
        # the transform helpers: function X(a,b){return{op:N,value:a,factor:b}} and friends;
        # name -> (op, ((field, argument index or "rest"), …))
        self.helper = {}
        for m in re.finditer(r'function (' + ID + r')\(([^)]*)\)\{return\{op:(\d+),([^{}]*)\}\}', src):
            params = [p.strip() for p in m.group(2).split(",") if p.strip()]
            fields = []
            for fv in m.group(4).split(","):
                f, _, v = fv.partition(":")
                if "..." + v in params:
                    fields.append((f, "rest"))
                elif v in params:
                    fields.append((f, params.index(v)))
                else:
                    fields = None
                    break
            if fields:
                self.helper[m.group(1)] = (int(m.group(3)), tuple(fields))
        self.var_const = {}  # minified variable -> constant colour (`new Color(new RGBA(…))`)
        if self.rgba:
            for m in re.finditer(r'[,; ](' + ID + r')=new ' + re.escape(self.color) + r'\(new ' +
                                 re.escape(self.rgba) + r'\((\d+),(\d+),(\d+),([\d.]+)\)\)', src):
                self.var_const.setdefault(m.group(1), tuple(float(x) for x in m.groups()[1:]))

    def sem_of(self, op, fields):
        """The meaning of a transform node `{op: N, <fields>}`."""
        f = set(fields)
        if op in self.op:
            return self.op[op]
        if f == {"values"}:
            return "oneOf"
        if f == {"if", "then", "else"}:
            return "ifDefinedThenElse"
        if f == {"value", "background"}:
            return "opaque"
        if f == {"value", "opacity"}:
            return "opacity"
        if f == {"color", "with", "ratio"}:
            return "mix"
        if f == {"value", "background", "factor", "transparency"}:
            return "lessProminent"   # not evaluated (apply() stops with an ExtractError); no slot uses it
        return None

    def summary(self):
        """A one-line description of the resolved names, for the extraction report."""
        helpers = {n: self.sem_of(op, [f for f, _ in fs]) for n, (op, fs) in self.helper.items()}
        return (f"registerColor={self.register} Color={self.color} RGBA={self.rgba} "
                f"helpers={dict(sorted(helpers.items()))}")


class Registry:
    def __init__(self, bundle_path, git_pkg_path):
        """Read the workbench bundle and the git extension's manifest and collect the default
        expression of every registered colour key (and the terminal ANSI colours); raises
        ExtractError when a file cannot be read.
        """
        try:
            self.src = open(bundle_path, encoding="utf-8").read()
        except OSError as e:
            raise ExtractError(f"cannot read the workbench bundle: {e}")
        self.names = Minified(self.src, os.path.basename(bundle_path))
        self.defaults = {}   # key -> expression text
        self.var_key = {}    # minified variable -> key
        reg = re.escape(self.names.register)
        for m in re.finditer(r'(?:(' + ID + r')=)?(?<![\w$.])' + reg + r'\("([A-Za-z0-9.\-]+)",', self.src):
            key = m.group(2)
            expr, _ = self.arg(m.end())
            if key not in self.defaults:
                self.defaults[key] = expr
            if m.group(1):
                self.var_key[m.group(1)] = key
        for m in re.finditer(r'"(terminal\.ansi[A-Za-z]+)":\{index:\d+,defaults:(\{[^}]*\})', self.src):
            self.defaults[m.group(1)] = m.group(2)
        try:
            colors = json.load(open(git_pkg_path))["contributes"]["colors"]
        except (OSError, KeyError, ValueError) as e:
            raise ExtractError(f"cannot read the git extension's colours ({git_pkg_path}): {e}")
        for c in colors:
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
        """Parse the registry default expression `text`."""
        self.t, self.i = text, 0

    def peek(self):
        """The next non-space character of the text, or the empty string at its end (spaces are
        skipped).
        """
        while self.i < len(self.t) and self.t[self.i] == " ":
            self.i += 1
        return self.t[self.i] if self.i < len(self.t) else ""

    def eat(self, c):
        """Consume the character `c`, or raise ExtractError saying where it was expected."""
        if self.peek() != c:
            raise ExtractError(f"cannot parse `{self.t[:160]}`: expected `{c}` at {self.i}")
        self.i += 1

    def seq(self, open_, close):
        """Parse a `open_`...`close` delimited, comma-separated list of expressions and return them
        as a list.
        """
        self.eat(open_)
        out = []
        while self.peek() != close:
            if self.peek() == "":
                raise ExtractError(f"cannot parse `{self.t[:160]}`: unterminated `{open_}`")
            if self.t.startswith("...", self.i):
                self.i += 3
            out.append(self.parse())
            if self.peek() == ",":
                self.eat(",")
        self.eat(close)
        return out

    def parse(self):
        """Parse one expression into a tuple tree: object, list, literal, number, null, variable,
        call or method call.
        """
        c = self.peek()
        if c == "{":
            self.eat("{")
            d = {}
            while self.peek() != "}":
                m = re.match(r"[A-Za-z]+", self.t[self.i:])
                if not m:
                    raise ExtractError(f"cannot parse `{self.t[:160]}`: object key expected at {self.i}")
                k = m.group(0)
                self.i += len(k)
                self.eat(":")
                d[k] = self.parse()
                if self.peek() == ",":
                    self.eat(",")
            self.eat("}")
            return ("obj", d)
        if c == "[":
            return ("list", self.seq("[", "]"))
        if c in "\"'":
            j = self.t.index(c, self.i + 1)
            v = self.t[self.i + 1:j]
            self.i = j + 1
            return self.postfix(("lit", v))
        m = re.match(r"-?\d*\.?\d+", self.t[self.i:])
        if m and (c.isdigit() or c in ".-"):
            self.i += len(m.group(0))
            return ("num", float(m.group(0)))
        if self.t.startswith("void 0", self.i):
            self.i += 6
            return ("null",)
        m = re.match(ID + r"(?:\." + ID + r")*", self.t[self.i:])
        if not m:
            raise ExtractError(f"cannot parse `{self.t[:160]}` at `{self.t[self.i:self.i + 20]}`")
        name = m.group(0)
        self.i += len(name)
        if self.peek() == "(":
            args = self.seq("(", ")")
            head, _, meth = name.rpartition(".")
            if meth in ("transparent", "darken", "lighten") and head:
                return self.postfix(("method", meth, ("var", head), args))
            return self.postfix(("call", name, args))
        if name == "null":
            return ("null",)
        return self.postfix(("var", name))

    def postfix(self, e):
        """Wrap `e` in a method-call node for every `.name(args)` that follows it."""
        while self.peek() == ".":
            self.eat(".")
            m = re.match(ID, self.t[self.i:])
            if not m:
                raise ExtractError(f"cannot parse `{self.t[:160]}`: method name expected at {self.i}")
            self.i += len(m.group(0))
            e = ("method", m.group(0), e, self.seq("(", ")"))
        return e


class Theme:
    def __init__(self, reg, themes_dir, top):
        """Load the theme file `top` of `themes_dir` with its `include` chain and merge the chain's
        colours and token rules, the later file winning; `reg` is the Registry used for colours the
        theme leaves out.
        """
        self.reg = reg
        self.themes_dir = themes_dir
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
        """The theme file `name` as a list of its included files (base first) ending with the file
        itself; raises ExtractError when unreadable.
        """
        try:
            d = json.load(open(os.path.join(self.themes_dir, name)))
        except (OSError, ValueError) as e:
            raise ExtractError(f"cannot read the theme {name}: {e}")
        d["_file"] = name[:-5]
        return (self.load(d["include"][2:]) if "include" in d else []) + [d]

    # registry evaluation (colorUtils.resolveColorValue)
    def get(self, key, depth=0):
        """(Col or None, source) of a colour key in this theme."""
        if key in self.colors:
            return Col.hex(self.colors[key]), self.where[key]
        if key not in self.reg.defaults:
            raise ExtractError(f"colour key {key} is neither in the theme chain of {self.name} nor registered "
                               f"(`{self.reg.names.register}(\"{key}\", …)`)")
        if depth > 40:
            raise ExtractError(f"colour key {key}: reference cycle")
        text = self.reg.defaults[key]
        try:
            e = Expr(text).parse()
            if e[0] == "obj" and "op" not in e[1]:
                e = e[1].get(self.kind, ("null",))
            return self.ev(e, depth), "reg"
        except ExtractError as err:
            if str(err).startswith("in "):
                raise
            raise ExtractError(f"in {key} = `{text[:160]}`: {err}") from None

    def ev(self, e, depth):
        """Evaluate the parsed expression `e` to a Col, or None for null, following references
        through the registry (`depth` guards against cycles).
        """
        n = self.reg.names
        k = e[0]
        if k == "null":
            return None
        if k == "lit":
            return Col.hex(e[1])
        if k == "obj":       # an inline transform {op: N, …}
            d = e[1]
            if "op" not in d or d["op"][0] != "num":
                raise ExtractError(f"an object without `op`: {sorted(d)}")
            op = int(d["op"][1])
            fields = [f for f in d if f != "op"]
            return self.apply(n.sem_of(op, fields), f"{{op:{op},{','.join(fields)}}}", d, depth)
        if k == "var":
            name = e[1]
            head, _, attr = name.rpartition(".")
            if head == n.color and attr in n.named:
                return Col(*n.named[attr])
            if name in n.var_const:
                return Col(*n.var_const[name])
            if name in self.reg.var_key:
                return self.get(self.reg.var_key[name], depth + 1)[0]
            raise ExtractError(f"unknown variable {name} (not a registered colour, not a constant "
                               f"`new {n.color}(new {n.rgba}(…))`, not {n.color}.<constant>)")
        if k == "method":
            _, m, obj, args = e
            if obj == ("var", n.color) and m == "fromHex":
                return Col.hex(args[0][1])
            c = self.ev(obj, depth)
            if c is None:
                return None
            if m not in ("transparent", "darken", "lighten"):
                raise ExtractError(f"unknown Color method .{m}()")
            return getattr(c, m)(args[0][1])
        if k == "call":
            _, fn, args = e
            if fn == n.color + ".fromHex":
                return Col.hex(args[0][1])
            if fn not in n.helper:
                raise ExtractError(f"unknown function {fn} (not a colour transform helper "
                                   f"`function {fn}(…){{return{{op:N,…}}}}`)")
            op, fields = n.helper[fn]
            d = {}
            for f, idx in fields:
                if idx == "rest":
                    d[f] = ("list", args)
                elif idx < len(args):
                    d[f] = args[idx]
            return self.apply(n.sem_of(op, [f for f, _ in fields]), f"{fn} (op {op})", d, depth)
        raise ExtractError(f"unknown expression {e}")

    def apply(self, sem, what, d, depth):
        """Evaluate the colour transform of meaning `sem` (`what` names it in error messages) whose
        fields are `d`; raises ExtractError for an unknown transform or missing fields.
        """
        try:
            if sem in ("darken", "lighten", "transparent"):
                c = self.ev(d["value"], depth)
                return None if c is None else getattr(c, sem)(d["factor"][1])
            if sem == "opacity":
                c = self.ev(d["value"], depth)
                return None if c is None else c.with_opacity(d["opacity"][1])
            if sem == "oneOf":
                for a in d["values"][1]:
                    c = self.ev(a, depth)
                    if c is not None:
                        return c
                return None
            if sem == "ifDefinedThenElse":
                return self.ev(d["then"] if self.ev(d["if"], depth) is not None else d["else"], depth)
            if sem == "opaque":
                c, bg = self.ev(d["value"], depth), self.ev(d["background"], depth)
                return c.opaque_on(bg) if c and bg else c
            if sem == "mix":
                a = self.ev(d["color"], depth) or Col(0, 0, 0, 0)
                b = self.ev(d["with"], depth) or Col(0, 0, 0, 0)
                return a.mix(b, d["ratio"][1])
        except (KeyError, IndexError, TypeError) as err:
            raise ExtractError(f"{what}: a {sem} node without the expected fields ({sorted(d)}: {err})")
        raise ExtractError(f"{what}: colour transform not known to the extractor "
                           f"(fields {sorted(d)}; known: darken, lighten, transparent, opacity, oneOf, "
                           f"ifDefinedThenElse, opaque, mix)")

    # TextMate matching (vscode-textmate)
    def token(self, stack):
        def pm(sel, sc):
            """Whether the scope `sc` is the selector `sel` or lies below it (`sel` followed by a
            dot).
            """
            return sc == sel or sc.startswith(sel + ".")

        def match(parts):
            """The specificity (selector depth, number of ancestor selectors) of the rule selector
            `parts` against the scope stack, or None when it does not match.
            """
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
#   "lean4:<id>" a colour the Lean 4 extension contributes;
#   "alpha:<key>:<AA>" is <key> at alpha AA (IDEiL-only roles);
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
    ("tabBarBorder", "editorGroupHeader.tabsBorder", "editorGroupHeader.connectedTabsBackground", "", TB, True),  # bg = the connected strip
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
    # The restricted-mode banner: VS Code's presets leave these to the registry defaults, which
    # are the list's active selection (and `editorInfo.foreground` for the icon); the snapshot
    # has no value for them (OPTIONAL_KEYS), so the presets leave the slots unset and the
    # painters follow the list selection, the same colours.
    ("banner", "banner.foreground", "banner.background", "", "banner.background", True),
    ("bannerIcon", "banner.iconForeground", "", "", "banner.background", True),
    # Infoview (the Lean infoview is drawn with the editor's colours)
    # the names, the turnstile and the case labels in the Lean 4 extension's colours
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
    "banner.background": "list.activeSelectionBackground",
    "banner.foreground": "list.activeSelectionForeground",
    "banner.iconForeground": "editorInfo.foreground",
}

# Keys the vendored snapshot may lack: a preset that does not set them leaves their slots unset
# (`rows_of`); an imported theme that sets them gets them (the importer reads every mapped key).
OPTIONAL_KEYS = {"banner.background", "banner.foreground", "banner.iconForeground"}


# The importer's fallbacks for a token slot (Ideil/Project/ThemeImport.lean): scope stacks tried in
# order, below `source.lean4` and by scope prefix as the slot's own, when no token rule of an
# imported theme matches the slot's own stack. The presets do not use them.
TOKEN_FALLBACK = {
    "tokKeyword": ["keyword.control", "storage.type", "storage"],
    "tokHashCommand": ["keyword.control.directive", "keyword.control", "meta.preprocessor"],
    "tokDocComment": ["comment.block", "comment"],
    "tokInterp": ["punctuation.definition.template-expression", "keyword"],
    "tokChar": ["constant.character", "string"],
    "tokNumber": ["constant.numeric", "constant"],
    "tokAttribute": ["entity.other.attribute-name", "keyword"],
    "tokSorry": ["invalid"],
    "semFunction": ["support.function", "entity.name"],
    "semVariable": ["variable", "support.variable"],
    "semProperty": ["variable.other.object.property", "support.variable.property", "variable"],
}


def mapping_keys(slots=SLOTS):
    """Every key the slot mapping resolves (fg, bg, base, and the editor background)."""
    ks = {E}
    for _, fk, bk, _, base, _ in slots:
        ks |= {k for k in (fk, bk, base) if k}
    return sorted(ks)

# ---------------------------------------------------------------------------------------------
# Extraction: an installed VS Code -> a snapshot


class Source:
    """The files of one VS Code (an installed app or the self-test fixture)."""

    def __init__(self, app, ext_dir):
        """The files of the VS Code app at `app` and of the extensions directory `ext_dir`."""
        self.app = app
        self.res = os.path.join(app, "Contents/Resources/app")
        self.themes = os.path.join(self.res, "extensions/theme-defaults/themes")
        self.bundle = os.path.join(app, BUNDLE_REL)
        self.git_pkg = os.path.join(self.res, "extensions/git/package.json")
        self.ext_dir = ext_dir

    def version(self):
        """The VS Code version from its package.json; raises ExtractError when unreadable."""
        try:
            return json.load(open(os.path.join(self.res, "package.json")))["version"]
        except (OSError, KeyError, ValueError) as e:
            raise ExtractError(f"cannot read the VS Code version ({self.res}/package.json): {e}")

    def commit(self):
        """The VS Code commit from product.json, or the empty string when unknown."""
        try:
            return json.load(open(os.path.join(self.res, "product.json"))).get("commit", "")
        except (OSError, ValueError):
            return ""

    def lean_ext(self):
        """The directory name of the newest installed Lean 4 extension, or the empty string when
        there is none.
        """
        try:
            ext = sorted(d for d in os.listdir(self.ext_dir) if d.startswith("leanprover.lean4-"))
        except OSError:
            ext = []
        return ext[-1] if ext else ""

    def lean_colors(self):
        """The colours the Lean 4 extension contributes, as {id: defaults}; empty when it is not
        installed.
        """
        e = self.lean_ext()
        if not e:
            return {}
        try:
            pkg = json.load(open(os.path.join(self.ext_dir, e, "package.json")))
        except (OSError, ValueError) as err:
            raise ExtractError(f"cannot read the Lean 4 extension's package.json: {err}")
        return {c["id"]: c["defaults"] for c in pkg.get("contributes", {}).get("colors", [])}


def resolve(th, key, lean_colors):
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
        # a colour the Lean 4 extension contributes (`contributes.colors`, its
        # `dark` / `light` default; a default naming another key is that key's colour)
        d = lean_colors.get(key[6:])
        if d is None:
            return "", "null"
        v = d["light" if th.kind == "light" else "dark"]
        if v.startswith("#"):
            return v.upper(), "lean4 " + key[6:]
        h, s2 = resolve(th, v, lean_colors)
        return h, f"lean4 {key[6:]} -> {v}: {s2}"
    if key.startswith("alpha:"):
        _, k, aa = key.split(":")
        c, src = th.get(k)
        return c.css()[:7] + aa, f"{k} ({src}) at alpha {aa}"
    c, src = th.get(key)
    if c is None and key in NULL_FALLBACK:
        h, s2 = resolve(th, NULL_FALLBACK[key], lean_colors)
        return h, f"null -> {NULL_FALLBACK[key]}: {s2}"
    if c is None:
        return "", "null"
    return c.css(), src


def extract(source, presets=PRESETS, keys=None):
    """The snapshot of an installed VS Code: per preset, value / source (/ fontStyle) of every key."""
    if not os.path.exists(source.bundle):
        raise ExtractError(f"no VS Code at {source.app} (no {BUNDLE_REL})")
    reg = Registry(source.bundle, source.git_pkg)
    lean = source.lean_colors()
    keys = keys or mapping_keys()
    snap = {"schema": SCHEMA, "vscode": source.version(),
            "extracted": datetime.date.today().isoformat(),
            "origin": "extracted by scripts/gen-theme-vscode.py --refresh from the installed VS Code" +
                      (f" (product.json commit {source.commit()})" if source.commit() else ""),
            "lean4Extension": source.lean_ext(), "presets": {}}
    for name, f in presets:
        th = Theme(reg, source.themes, f)
        ks = {}
        for k in keys:
            try:
                h, src = resolve(th, k, lean)
            except ExtractError as e:
                raise ExtractError(f"{f}: {e}") from None
            ent = {"value": h, "src": src}
            if k.startswith("tm:"):
                _, fs = th.token((LEAN + k[3:]).split())
                fl = " ".join(sorted(x for x in fs.split() if x in ("bold", "italic", "underline")))
                if fl:
                    ent["fontStyle"] = fl
            ks[k] = ent
        snap["presets"][name] = {"file": f, "name": th.name, "kind": th.kind, "keys": ks}
    return snap, reg.names

# ---------------------------------------------------------------------------------------------
# Snapshot -> rows -> Lean


def rows_of(pre, slots=SLOTS):
    """The slot rows of the snapshot preset `pre`: for every slot its keys, values, sources, flags,
    the base colour and the output values blended onto that base.
    """
    ks = pre["keys"]

    def val(k):
        """The (value, source) of key `k` in the snapshot, or empty strings for no key; raises
        ExtractError when the snapshot lacks the key.
        """
        if not k:
            return "", ""
        if k not in ks and k in OPTIONAL_KEYS:
            return "", ""
        if k not in ks:
            raise ExtractError(f"the snapshot has no key {k} (preset {pre['file']}): run --refresh")
        return ks[k]["value"], ks[k]["src"]
    out = []
    for slot, fk, bk, flags, base, new in slots:
        fg, fsrc = val(fk)
        bg, bsrc = val(bk)
        basehex, _ = val(base)
        if len(basehex) == 9:
            basehex = blend_hex(basehex, val(E)[0])
        fl = set(flags.split()) if flags else set()
        if fk.startswith("tm:"):
            fl |= set(ks[fk].get("fontStyle", "").split())
        out.append(dict(slot=slot, fgKey=fk, fg=fg, fgSrc=fsrc, bgKey=bk, bg=bg, bgSrc=bsrc,
                        flags=" ".join(sorted(fl)), base=basehex[:7], new=new,
                        fgOut=blend_hex(fg, basehex) if fg else "",
                        bgOut=blend_hex(bg, basehex) if bg else ""))
    return out


def lean_str(s):
    """The Lean string literal for `s` (backslashes and double quotes escaped)."""
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


LEAN_HEADER = ("/-\nReleased under Apache 2.0 license as described in the file LICENSE.\n"
               "Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)\n-/")
LEAN_WIDTH = 100  # docs/STYLE.md: at most 100 codepoints per line


def emit(snap):
    """The full text of the Lean source file for the snapshot `snap`."""
    def wrap_row(fields, last):
        """One row of a preset table as Lean lines of at most `LEAN_WIDTH` codepoints: the fields of
        the structure instance filled greedily, continuation lines 4 spaces in. A field never splits
        (the longest is far below the limit)."""
        lines, cur = [], "  { " + fields[0]
        for fld in fields[1:]:
            if len(cur) + len(", " + fld) + 1 > LEAN_WIDTH:  # + 1: the "," ending the line
                lines.append(cur + ",")
                cur = "    " + fld
            else:
                cur += ", " + fld
        end = " }" + ("]" if last else ",")
        if len(cur) + len(end) > LEAN_WIDTH:
            lines.append(cur)
            cur = "    }" + ("]" if last else ",")
        else:
            cur += end
        lines.append(cur)
        return lines

    o = []
    o.append(LEAN_HEADER)
    o.append("import Ideil.UI.ThemeSlot\n")
    o.append("/-!\n# VS Code colors of the theme slots\n")
    o.append("`scripts/gen-theme-vscode.py` generates this file from VS Code " + snap["vscode"] +
             " and the")
    o.append("Lean 4 extension's grammar (" + (snap["lean4Extension"] or "?") + "). These are the "
             "sources:\n")
    o.append("* the built-in themes in `extensions/theme-defaults/themes`;")
    o.append("* the color registry in `out/vs/workbench/workbench.desktop.main.js`;")
    o.append("* `extensions/git/package.json`.\n")
    o.append("The generator reads them through the vendored snapshot `vendor/vscode-theme/vscode-" +
             snap["vscode"] + ".json`.")
    o.append("Do not edit this file by hand. Generate it again instead. `--check` (qa stage "
             "`theme-sync`)")
    o.append("compares this file with the output of the generator. The color values are the values "
             "of VS Code")
    o.append("(MIT, see `docs/THIRD-PARTY.md`).\n")
    o.append("There is one row for each slot and preset. A row has these values:\n")
    o.append("* the VS Code key (or `tm:<scope>` for a TextMate token color of the Lean grammar);")
    o.append("* the value as VS Code writes it (`#RRGGBB` or `#RRGGBBAA`);")
    o.append("* the source of the value: the theme file, `reg` (the default of the color registry), "
             "or `tm …`")
    o.append("  (the token rule that wins);")
    o.append("* the base onto which the alpha colors are blended;")
    o.append("* the blended values (`fgOut`/`bgOut`), which the preset uses (`ThemeVsCode.blend`).\n")
    o.append("The Dark 2026 table of `docs/THEMES.md` is `ThemeVsCode.markdown dark2026Rows` (a unit "
             "test checks")
    o.append("this).\n")
    o.append("## Main definitions\n")
    o.append("* `Row`: one slot of one preset.")
    o.append("* `dark2026Rows`, `darkModernRows`, `light2026Rows`, `darkPlusVsRows`, `lightPlusVsRows`:")
    o.append("  the tables of the five presets, one row for each `ThemeSlot` in the slot order of the "
             "generator.")
    o.append("* `vsCodeVersion`: the VS Code release from which the values come.")
    o.append("* `keyMap`, `KeyRow`: the slot mapping itself (keys, flags, the surface, token "
             "fallbacks).")
    o.append("  `Ideil.Project.ThemeImport` reads and writes VS Code theme files with it. See also")
    o.append("  `nullFallbacks`.\n")
    o.append("## References\n")
    o.append("* `docs/design/chrome.md`: the slot mapping and the blend.")
    o.append("* `docs/design/theme-designer.md`: the vendored snapshot and the sync check.\n-/\n")
    o.append("namespace Ideil.UI.ThemeVsCode\n")
    o.append("/-- The colors of one theme slot in one VS Code preset. These are the keys read, the values "
             "as VS\nCode writes them with their sources, and the opaque colors that the preset uses. "
             "Empty strings\nstand for \"no such color\". -/\n"
             "structure Row where\n"
             "  /-- The theme slot. -/\n  slot : ThemeSlot\n"
             "  /-- The VS Code key of the foreground. It is one of these:\n\n"
             "  * a color key;\n"
             "  * `tm:<scope>` (a TextMate token color of the Lean grammar);\n"
             "  * `lean4:<key>` (a key of the Lean 4 extension);\n"
             "  * `alpha:<key>:<AA>` (`<key>` at alpha `AA`). -/\n"
             "  fgKey : String := \"\"\n"
             "  /-- The foreground as VS Code writes it, `#RRGGBB` or `#RRGGBBAA`. -/\n"
             "  fg : String := \"\"\n"
             "  /-- Where `fg` came from: the theme file, `reg` (the default of the color registry), "
             "`tm …` (the\n  token rule that wins) or a fallback. -/\n"
             "  fgSrc : String := \"\"\n"
             "  /-- The VS Code key of the background (the forms of `fgKey`). -/\n"
             "  bgKey : String := \"\"\n"
             "  /-- The background as VS Code writes it, `#RRGGBB` or `#RRGGBBAA`. -/\n"
             "  bg : String := \"\"\n"
             "  /-- Where `bg` came from (the forms of `fgSrc`). -/\n"
             "  bgSrc : String := \"\"\n"
             "  /-- Font flags, separated by spaces (`bold`, `italic`, …): the flags of the mapping and "
             "the\n  `fontStyle` of a token rule. -/\n"
             "  flags : String := \"\"\n"
             "  /-- The opaque `#RRGGBB` surface on which the slot is drawn, onto which alpha values "
             "are\n  blended. -/\n"
             "  base : String := \"\"\n"
             "  /-- `fg` blended onto `base`, `#RRGGBB`: the foreground that the preset uses. -/\n"
             "  fgOut : String := \"\"\n"
             "  /-- `bg` blended onto `base`, `#RRGGBB`: the background that the preset uses. -/\n"
             "  bgOut : String := \"\"\n"
             "  /-- True if the slot is outside the original 74 slots, which older `theme.conf` "
             "files list. -/\n"
             "  new : Bool := false\nderiving Repr, BEq, Inhabited\n")
    o.append("/-- The VS Code release from which the values of the tables come. -/")
    o.append("def vsCodeVersion : String := " + lean_str(snap["vscode"]) + "\n")
    for name, f in PRESETS:
        pre = snap["presets"][name]
        o.append(f"/-- `{f}` ({pre['name']}). -/")
        o.append(f"def {name}Rows : Array Row := #[")
        rows = rows_of(pre)
        for i, r in enumerate(rows):
            fields = [f"slot := .{r['slot']}"]
            for k in ("fgKey", "fg", "fgSrc", "bgKey", "bg", "bgSrc", "flags", "base", "fgOut", "bgOut"):
                if r[k]:
                    fields.append(f"{k} := {lean_str(r[k])}")
            if r["new"]:
                fields.append("new := true")
            o.extend(wrap_row(fields, i + 1 == len(rows)))
        o.append("")
    o.extend(emit_key_map(wrap_row))
    o.append("end Ideil.UI.ThemeVsCode")
    return "\n".join(o) + "\n"

def emit_key_map(wrap_row):
    """The Lean lines of the slot mapping itself (`KeyRow`, `keyMap`, `nullFallbacks`): the keys an
    imported VS Code theme is read through and an exported one written with (`wrap_row` lays out a
    table row as `emit` does).
    """
    o = []
    o.append("/-- The VS Code keys of one theme slot. This is the mapping with which the tables above "
             "are\ngenerated. IDEiL reads an imported VS Code theme through it, and writes an "
             "exported theme with it\n(`Ideil.Project.ThemeImport`). Empty strings stand for "
             "\"no key\". -/\n"
             "structure KeyRow where\n"
             "  /-- The theme slot. -/\n  slot : ThemeSlot\n"
             "  /-- The key of the foreground (the forms of `Row.fgKey`). -/\n"
             "  fgKey : String := \"\"\n"
             "  /-- The key of the background (the forms of `Row.fgKey`). -/\n"
             "  bgKey : String := \"\"\n"
             "  /-- The own font flags of the mapping, separated by spaces (the `fontStyle` of a "
             "token rule\n  comes on top). -/\n"
             "  flags : String := \"\"\n"
             "  /-- The key of the surface on which the slot is drawn. Alpha colors are blended onto "
             "its value.\n  -/\n"
             "  base : String := \"\"\n"
             "  /-- For a token slot: scope stacks tried in order when no token rule matches the "
             "scope of\n  `fgKey`. -/\n"
             "  tokenAlt : Array String := #[]\n"
             "deriving Repr, BEq, Inhabited\n")
    o.append("/-- The slot mapping, one row for each slot in the slot order of the generator. -/")
    o.append("def keyMap : Array KeyRow := #[")
    for i, (slot, fk, bk, flags, base, _) in enumerate(SLOTS):
        fields = [f"slot := .{slot}"]
        for k, v in (("fgKey", fk), ("bgKey", bk), ("flags", flags), ("base", base)):
            if v:
                fields.append(f"{k} := {lean_str(v)}")
        if slot in TOKEN_FALLBACK:
            fields.append("tokenAlt := #[" + ", ".join(lean_str(x) for x in TOKEN_FALLBACK[slot]) + "]")
        o.extend(wrap_row(fields, i + 1 == len(SLOTS)))
    o.append("")
    o.append("/-- Where VS Code takes a color from when a theme has none at all for its key (null): "
             "`(key,\nfallback key)`. -/")
    o.append("def nullFallbacks : Array (String × String) := #[")
    items = list(NULL_FALLBACK.items())
    for i, (k, v) in enumerate(items):
        o.append(f"  ({lean_str(k)}, {lean_str(v)})" + ("]" if i + 1 == len(items) else ","))
    o.append("")
    return o

# ---------------------------------------------------------------------------------------------
# Snapshot files


def dump_snapshot(snap):
    """One key per line, sorted: small diffs between versions."""
    o = ["{"]
    for k in ("schema", "vscode", "extracted", "origin", "lean4Extension"):
        o.append(f"  {json.dumps(k)}: {json.dumps(snap[k])},")
    o.append('  "presets": {')
    names = list(snap["presets"])
    for i, name in enumerate(names):
        pre = snap["presets"][name]
        o.append(f"    {json.dumps(name)}: {{")
        for k in ("file", "name", "kind"):
            o.append(f"      {json.dumps(k)}: {json.dumps(pre[k])},")
        o.append('      "keys": {')
        ks = sorted(pre["keys"])
        for j, k in enumerate(ks):
            o.append(f"        {json.dumps(k)}: {json.dumps(pre['keys'][k], sort_keys=True)}" +
                     ("," if j + 1 < len(ks) else ""))
        o.append("      }")
        o.append("    }" + ("," if i + 1 < len(names) else ""))
    o.append("  }")
    o.append("}")
    return "\n".join(o) + "\n"


def load_snapshot(path):
    """Read the snapshot file at `path` and check its schema number; raises ExtractError otherwise.
    """
    try:
        snap = json.load(open(path, encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise ExtractError(f"cannot read the snapshot {path}: {e}")
    if snap.get("schema") != SCHEMA:
        raise ExtractError(f"{path}: schema {snap.get('schema')} (expected {SCHEMA})")
    return snap


def snapshot_from_lean(text):
    """A snapshot rebuilt from a generated ThemeVsCode.lean (the rows hold every value the mapping
    uses; a base key no row names as fg / bg is stored as the blended base the rows carry)."""
    ver = re.search(r'def vsCodeVersion : String := "([^"]*)"', text).group(1)
    ext = re.search(r"extension's grammar \(([^)]*)\)", text).group(1)
    snap = {"schema": SCHEMA, "vscode": ver, "extracted": "", "origin": "", "lean4Extension": ext,
            "presets": {}}
    for name, f in PRESETS:
        m = re.search(r"/-- `" + re.escape(f) + r"` \((.*)\)\. -/\ndef " + name + r"Rows : Array Row := #\[\n(.*?)\]\n",
                      text, re.S)
        title, body = m.group(1), m.group(2)
        rows = []  # a row may span several lines: each `slot :=` starts the next one
        for k, v in re.findall(r'(\w+) := ("(?:[^"\\]|\\.)*"|true|\.\w+)', body):
            if k == "slot":
                rows.append({})
            rows[-1][k] = json.loads(v) if v.startswith('"') else v
        if len(rows) != len(SLOTS):
            raise ExtractError(f"{f}: {len(rows)} rows, the mapping has {len(SLOTS)} slots")
        ks = {}
        for r, (slot, fk, bk, flags, base, _) in zip(rows, SLOTS):
            if r["slot"] != "." + slot:
                raise ExtractError(f"{f}: row {r['slot']} where the mapping has {slot}")
            for key, v, s in ((fk, "fg", "fgSrc"), (bk, "bg", "bgSrc")):
                if key:
                    ent = {"value": r.get(v, ""), "src": r.get(s, "")}
                    if key.startswith("tm:"):
                        fl = sorted(set(r.get("flags", "").split()) - set(flags.split()))
                        if fl:
                            ent["fontStyle"] = " ".join(fl)
                    if ks.setdefault(key, ent) != ent:
                        raise ExtractError(f"{f}: {key} has two values ({ks[key]} and {ent})")
        for r, (slot, _, _, _, base, _) in zip(rows, SLOTS):
            ks.setdefault(base, {"value": r["base"], "src": "(the blended base of the generated rows)"})
        snap["presets"][name] = {"file": f, "name": title, "kind": "light" if "light" in f else "dark",
                                 "keys": ks}
    return snap


def diff(a, b, slots=SLOTS):
    """Slot changes between two snapshots: (visible, same-output) lists of
    (preset, slot, field, old, new, old src, new src)."""
    vis, inv = [], []
    for name, _ in PRESETS:
        if name not in a["presets"] or name not in b["presets"]:
            continue
        ra, rb = rows_of(a["presets"][name], slots), rows_of(b["presets"][name], slots)
        for x, y in zip(ra, rb):
            for fld, raw, src in (("fgOut", "fg", "fgSrc"), ("bgOut", "bg", "bgSrc"), ("flags", "flags", None)):
                if x[fld] != y[fld]:
                    vis.append((name, x["slot"], fld, x[fld], y[fld], x.get(src, ""), y.get(src, "")))
                elif x[raw] != y[raw] or (src and x[src] != y[src]):
                    inv.append((name, x["slot"], raw, x[raw], y[raw], x.get(src, ""), y.get(src, "")))
    return vis, inv


def print_diff(a, b, out=sys.stdout):
    """Write a report of the slot changes from snapshot `a` to `b` to `out` (stdout by default) and
    return the visible and invisible change lists.
    """
    vis, inv = diff(a, b)
    out.write(f"VS Code {a['vscode']} -> {b['vscode']}: {len(vis)} visible slot change(s) "
              f"(the blended colour or the flags), {len(inv)} without a visible effect "
              f"(raw value or source only)\n")
    for tag, lst in (("visible", vis), ("same output", inv)):
        for name, slot, fld, x, y, sx, sy in lst:
            out.write(f"  [{tag}] {name:12s} {slot:24s} {fld:6s} {x or '-':10s} -> {y or '-':10s}"
                      f"   ({sx or '-'} -> {sy or '-'})\n")
    return vis, inv

# ---------------------------------------------------------------------------------------------
# Self-test of the extractor (tests/fixtures/theme-vscode)


SELF_EXPECT = {  # tests/fixtures/theme-vscode, its dark theme; the values worked out by hand:
    "editor.background": "#202020",            # fixture-dark wins over fixture-base and the registry
    "editor.foreground": "#CCCCCC",            # fixture-base (the include chain)
    "foreground": "#CCCCCC", "focusBorder": "#0078D4", "errorForeground": "#F48771",   # literals
    "editor.selectionBackground": "#264F78",
    "widget.shadow": "#0000005C",              # transparent(Color.black, .36): alpha round(.36·255) = 0x5C
    "list.hoverBackground": "#CCCCCC1A",       # transparent(foreground, .1): 0x1A
    "button.hoverBackground": "#0060AA",       # darken(#0078D4, .2): HSL (206, 1, .416) -> l .333
    "badge.background": "#0078D4",             # oneOf(contrastBorder = null, focusBorder)
    "input.border": "#0078D4",                 # a bare reference to focusBorder's variable
    "checkbox.disabled.background": "#585858",  # inline {op:7} mix(#202020, #CCCCCC, .33): 32 + 172·.33 = 88
    "minimap.match": "#264F78CC",              # {op:8} opacity(selection, .8): 0xCC
    "toolbar.activeBackground": "#232323",     # ifDefinedThenElse(null, …, lighten(#202020, .1)): l .125 -> .138
    "fixture.opaque": "#767676",               # opaque(#CCCCCC80, #202020): 32 + .5·172 = 118
    "fixture.fromHex": "#11223380",            # Color.fromHex("#112233").transparent(.5)
    "diffEditor.insertedLineBackground": "#9BB95533",   # a constant new Color(new RGBA(155,185,85,.2))
    "terminal.ansiRed": "#CD3131",             # the ansiColorMap
    "gitDecoration.addedResourceForeground": "#81B88B",  # extensions/git/package.json
    "tm:keyword.other.lean4": "#FF7B72",       # fixture-dark `keyword` (later rule on a tie)
    "tm:invalid.illegal.lean4": "#FFA198",     # fixture-dark `invalid.illegal`, italic
    "lean4:lean4.infoView.turnstile": "#C586C0",   # the Lean 4 extension's package.json
    "alpha:errorForeground:40": "#F4877140",
}
# the fixture's names, and a renaming to minified names as a release makes them
RENAME = {"defCol": "Qx", "Tint": "nt", "Quad": "_i", "tFade": "Li", "tDim": "lh", "tLift": "Hb",
          "tAny": "V0", "tWhen": "_Ee", "tFlat": "EP", "cBtn": "zz", "cFocus": "kQ", "cFg": "y7"}


def self_test():
    """Check the extractor on the fixture in tests/fixtures/theme-vscode (a stand-in written by hand;
    also with every name renamed to a minified one, and with shapes it must diagnose without crashing) and the snapshot round trips;
    exits with the failures listed, or prints a summary.
    """
    import shutil
    import tempfile
    fails = []
    keys = sorted(SELF_EXPECT)

    def run(app, label):
        """Extract the dark preset of the fixture app `app` and record in `fails` every key that
        differs from SELF_EXPECT (`label` names the variant); returns the resolved names.
        """
        snap, names = extract(Source(app, os.path.join(FIXTURE, "extensions")),
                              presets=[("dark", "fixture-dark.json")], keys=keys)
        got = {k: v["value"] for k, v in snap["presets"]["dark"]["keys"].items()}
        for k, want in SELF_EXPECT.items():
            if got.get(k) != want:
                fails.append(f"{label}: {k} = {got.get(k)} (expected {want})")
        if snap["presets"]["dark"]["keys"]["tm:invalid.illegal.lean4"].get("fontStyle") != "italic":
            fails.append(f"{label}: tm:invalid.illegal.lean4 not italic")
        return names

    def bundle(app):
        """The path of the workbench bundle inside the app directory `app`."""
        return os.path.join(app, BUNDLE_REL)

    base = os.path.join(FIXTURE, "app")
    names = run(base, "fixture")
    if (names.register, names.color, names.rgba) != ("defCol", "Tint", "Quad"):
        fails.append(f"fixture: names {names.summary()}")
    tmp = tempfile.mkdtemp(prefix="ideil-theme-selftest.")
    broken = []
    try:
        # 1. every minified name renamed and the evaluator's op numbers permuted: the same values
        ren = os.path.join(tmp, "renamed")
        shutil.copytree(base, ren)
        src = open(bundle(ren)).read()
        src = re.sub(r"(?<![\w$.])(" + "|".join(map(re.escape, RENAME)) + r")(?![\w$])",
                     lambda m: RENAME[m.group(1)], src)
        perm = {"0": "10", "1": "11", "2": "12"}
        src = re.sub(r"(case |op:)([012])(?![\d.])", lambda m: m.group(1) + perm[m.group(2)], src)
        open(bundle(ren), "w").write(src)
        names = run(ren, "renamed")
        if (names.register, names.color, names.rgba) != ("Qx", "nt", "_i"):
            fails.append(f"renamed: names {names.summary()}")
        # 2. shapes the extractor does not know: a clear ExtractError, not a crash
        broken = [
            ("unknown helper", lambda s: s.replace('Qx("widget.shadow",{dark:Li(', 'Qx("widget.shadow",{dark:Zq(')),
            ("unknown transform", lambda s: s.replace("{return{op:4,values:v}}", "{return{op:4,vals:v}}")),
            ("unknown variable", lambda s: s.replace('Qx("input.border",kQ', 'Qx("input.border",kZ')),
            ("no registerColor", lambda s: re.sub(r"(?<![\w$.])Qx\(", "Qx.reg(", s)),
            ("no Color constants", lambda s: s.replace("static{this.white=", "static{this.whyte=")),
            ("no evaluator switch", lambda s: s.replace("?.darken(", "?.darker(")),
        ]
        for label, edit in broken:
            d = os.path.join(tmp, label.replace(" ", "-"))
            shutil.copytree(ren, d)
            s1 = open(bundle(d)).read()
            s2 = edit(s1)
            if s2 == s1:
                fails.append(f"{label}: the edit did not apply to the fixture")
                continue
            open(bundle(d), "w").write(s2)
            n_before = len(fails)
            try:
                run(d, label)
                if len(fails) == n_before:
                    fails.append(f"{label}: no error")
            except ExtractError as e:
                print(f"gen-theme-vscode self-test: {label}: diagnosed: {e}")
            except Exception as e:  # noqa: BLE001 — the point of the test
                fails.append(f"{label}: crashed with {type(e).__name__}: {e}")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    # 3. snapshot round trips on the product snapshot
    prod = load_snapshot(PRODUCT)
    if diff(prod, prod) != ([], []):
        fails.append("diff of the product snapshot with itself is not empty")
    if json.loads(dump_snapshot(prod)) != prod:
        fails.append("dump_snapshot does not round-trip")
    if fails:
        sys.exit("gen-theme-vscode self-test: FAIL\n  " + "\n  ".join(fails))
    print(f"gen-theme-vscode self-test: OK ({len(SELF_EXPECT)} keys on the fixture and on a renamed copy, "
          f"{len(broken)} unknown shapes diagnosed)")

# ---------------------------------------------------------------------------------------------


def lum(h):
    """The relative luminance (WCAG) of the `#RRGGBB` colour `h`."""
    def ch(c):
        """The linearised (gamma-expanded) value of one sRGB channel `c` (0-255)."""
        c = c / 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    h = h.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)


def installed():
    """The Source of the installed VS Code (VSCODE_APP and VSCODE_EXTENSIONS override the default
    locations).
    """
    return Source(os.environ.get("VSCODE_APP", "/Applications/Visual Studio Code.app"),
                  os.environ.get("VSCODE_EXTENSIONS", os.path.expanduser("~/.vscode/extensions")))


def pick_preset(snap, arg):
    """The preset of the snapshot named or filed `arg`, or the dark 2026 preset when it matches
    none.
    """
    for name, f in PRESETS:
        if arg in (name, f):
            return snap["presets"][name]
    return snap["presets"]["dark2026"]


def main():
    """Command-line entry: runs the mode named by the options (see the module docstring); an
    ExtractError exits with its message.
    """
    argv = sys.argv[1:]
    try:
        if "--check" in argv:
            new = emit(load_snapshot(PRODUCT))
            old = open(OUT, encoding="utf-8").read()
            rel = os.path.relpath(PRODUCT, ROOT)
            if new != old:
                import difflib
                sys.stdout.writelines(difflib.unified_diff(old.splitlines(True), new.splitlines(True), OUT,
                                                           "regenerated"))
                sys.exit(f"gen-theme-vscode: Ideil/UI/ThemeVsCode.lean differs from {rel}")
            print(f"gen-theme-vscode: OK (Ideil/UI/ThemeVsCode.lean matches {rel})")
        if "--self-test" in argv:
            self_test()
        if "--check" in argv or "--self-test" in argv:
            return
        if "--diff" in argv:
            i = argv.index("--diff")
            print_diff(load_snapshot(argv[i + 1]), load_snapshot(argv[i + 2]))
            return
        if "--from-lean" in argv:
            sys.stdout.write(dump_snapshot(snapshot_from_lean(open(argv[argv.index("--from-lean") + 1]).read())))
            return
        if "--diff-installed" in argv or "--refresh" in argv:
            snap, names = extract(installed())
            print(f"gen-theme-vscode: extracted VS Code {snap['vscode']} ({names.summary()})")
            if "--refresh" in argv:
                path = os.path.join(SNAPDIR, f"vscode-{snap['vscode']}.json")
                open(path, "w", encoding="utf-8").write(dump_snapshot(snap))
                print(f"gen-theme-vscode: wrote {os.path.relpath(path, ROOT)} (the product stays on "
                      f"{os.path.relpath(PRODUCT, ROOT)})")
            print_diff(load_snapshot(PRODUCT), snap)
            return
        snap_path = argv[argv.index("--snapshot") + 1] if "--snapshot" in argv else PRODUCT
        if "--contrast" in argv or "--dump" in argv:
            pre = pick_preset(load_snapshot(snap_path), argv[-1])
            for r in rows_of(pre):
                if "--dump" in argv:
                    print(f"{r['slot']:24s} fg {r['fg']:10s} [{r['fgSrc']}]  bg {r['bg']:10s} [{r['bgSrc']}] {r['flags']}")
                elif r["fgOut"]:
                    bg = r["bgOut"] or r["base"]
                    a, b = lum(r["fgOut"]), lum(bg)
                    print(f"{r['slot']:24s} {r['fgOut']} on {bg}  {(max(a, b) + .05) / (min(a, b) + .05):5.2f}")
            return
        sys.stdout.write(emit(load_snapshot(snap_path)))
    except ExtractError as e:
        sys.exit(f"gen-theme-vscode: {e}")


if __name__ == "__main__":
    main()
