#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The manual's Proved Properties chapter against the verdict of the sealed build: the check of the
rendered pages and the chapter's first page, written by the release itself from the verdict
(docs/design/proofs-package.md, "The release in three phases"). Run as `/usr/bin/python3 -I -S`.

    proved-pages.py check SITE --verdict OUT --sources MANUAL
    proved-pages.py render SITE --verdict OUT --sources MANUAL --into FILE
    proved-pages.py same SITE --verdict OUT --sources MANUAL --page FILE
    proved-pages.py selftest

SITE is a rendered manual (`html-multi`), phase-A data; OUT is the sealed build's `out/` (the
verdict: `proved.tsv`, `proved-subjects.tsv`, `ProvedProperties.lean`); MANUAL is the committed
`manual/` folder.

`check` parses every page of SITE with the standard library's HTML parser and requires:

* the chapter: `Proved-Properties/index.html`, and for each theorem module of `proved.tsv` exactly
  one page under `Proved-Properties/` that carries the module's section anchor (the id
  `proved-<slug of the module>`, slugs as Verso makes them, `slug`); the chapter holds no other
  page;
* the theorems the chapter shows: each docstring block (`<div class="namedocs">`) of a chapter
  page names its declaration in its permalink (`find/?domain=Verso.Genre.Manual.doc&name=<name>`);
  the set of these names is exactly the verdict's theorems (`read_verdict`: the rows of
  `proved-subjects.tsv`, which must be the docstrings `ProvedProperties.lean` shows), each shown
  once, on its module's page, with the label `theorem` and with the same name as the first
  constant of its signature (what the reader sees as the theorem's name);
* no page outside the chapter shows a docstring block of a declaration under `IdeilProofs.` or
  carries a theorem module's section anchor;
* the manual's shape: the root page, a page for each part that `manual/Manual.lean` includes, and
  a page for each chapter those parts include (unless the part is never split), at the path Verso
  gives it (its `file :=` or the slug of its title); at least that many pages in all.

What is compared is the theorems' names and their grouping; the statements and docstrings that the
group pages show are rendered by Verso in phase A, and no trusted rendering of them exists to
compare with. The check reads the pages as delivered; the manual's scripts and style sheets run in
the app's web view and could change what a group page shows after the check.

`render` writes the chapter's first page from OUT alone (the group pages' paths and anchors, read by
`check` from SITE, are its only links): the chapter's introduction as the verdict generated it (the
text of `ProvedProperties.lean` between its metadata and its first group), then every group's
title with each of its theorems' names, each linked to its block on the group page. The page holds
no script, loads no style sheet, image or font, and declares a content security policy that allows
none (`default-src 'none'; style-src 'unsafe-inline'`), so what it lists is the verdict whatever the
rest of the manual does. `same` passes when FILE is exactly what `render` writes.

Exit status: 0 when all is well, 1 on a problem (each printed), 2 on bad usage.
Python, not Lean: the release's phase C runs no repository program; this reads the rendered pages
as bytes with the standard library.
"""
import html
import html.parser
import os
import re
import stat
import sys
import tempfile
import urllib.parse

CHAPTER = "Proved-Properties"
PERMALINK = "find/?domain=Verso.Genre.Manual.doc&name="
MAX_PAGE = 64 << 20
VALID = frozenset("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
MANGLE = {"<": "_LT_", ">": "_GT_", ";": "_SEMI_", "‹": "_FLQ_", "›": "_FRQ_",
          "«": "_FLQQ_", "»": "_FLQQ_", "⟨": "_LANGLE_", "⟩": "_RANGLE_",
          "(": "_LPAR_", ")": "_RPAR_", "[": "_LSQ_", "]": "_RSQ_", "→": "_ARR_",
          "↦": "_MAPSTO_", "⊢": "_VDASH_"}
VOID = frozenset("area base br col embed hr img input link meta param source track wbr".split())
CSP = "default-src 'none'; style-src 'unsafe-inline'"


class Refused(Exception):
    """A site or a verdict that the check refuses; the message says why."""


def slug(s):
    """Verso's slug of a string (MultiVerso's `asSlug`): letters, digits, `-` and `_` kept, white
    space to `-`, a listed character to its name, any other to `___`."""
    return "".join(c if c in VALID else "-" if c.isspace() else MANGLE.get(c, "___") for c in s)


class Page(html.parser.HTMLParser):
    """The facts check reads from one page: every element id, and each docstring block's id,
    permalink name, label and first signature constant."""

    def __init__(self):
        """A parser with no page read yet."""
        super().__init__(convert_charrefs=True)
        self.ids, self.blocks = [], []
        self.cur, self.depth = None, 0
        self.text_into = None

    def handle_starttag(self, tag, attrs):
        """Track ids, docstring blocks and the parts of a block that check reads."""
        a = {k: (v or "") for k, v in attrs}
        if "id" in a:
            self.ids.append(a["id"])
        classes = a.get("class", "").split()
        if self.cur is None and tag == "div" and "namedocs" in classes:
            self.cur = {"id": a.get("id", ""), "name": None, "label": None, "sig": None,
                        "in_sig": False}
            self.depth = 0
        if self.cur is None:
            return
        if tag not in VOID:
            self.depth += 1
        c = self.cur
        if tag == "a" and c["name"] is None and a.get("href", "").startswith(PERMALINK):
            c["name"] = urllib.parse.unquote(a["href"][len(PERMALINK):])
        if tag == "span" and "label" in classes and c["label"] is None:
            c["label"] = ""
            self.text_into = ("label", self.depth)
        if tag == "pre" and "signature" in classes:
            c["in_sig"] = True
        if tag == "span" and c["in_sig"] and c["sig"] is None and "const" in classes and "token" in classes:
            c["sig"] = ""
            self.text_into = ("sig", self.depth)

    def handle_startendtag(self, tag, attrs):
        """A self-closed tag opens nothing."""
        depth = self.depth
        self.handle_starttag(tag, attrs)
        if self.cur is not None and tag not in VOID:
            self.depth = depth

    def handle_endtag(self, tag):
        """Close the parts of a block, and the block itself at its depth."""
        if self.cur is None or tag in VOID:
            return
        if self.text_into and self.text_into[1] == self.depth:
            self.text_into = None
        if tag == "pre":
            self.cur["in_sig"] = False
        self.depth -= 1
        if self.depth <= 0:
            self.blocks.append(self.cur)
            self.cur, self.depth, self.text_into = None, 0, None

    def handle_data(self, data):
        """The text of a label or of the first signature constant."""
        if self.cur is not None and self.text_into:
            self.cur[self.text_into[0]] += data


def read_page(path):
    """The parsed facts of the page at path (opened without following a link, at most MAX_PAGE
    bytes)."""
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as f:
        if not stat.S_ISREG(os.fstat(f.fileno()).st_mode):
            raise Refused(f"{path}: not a file")
        data = f.read(MAX_PAGE + 1)
    if len(data) > MAX_PAGE:
        raise Refused(f"{path}: larger than {MAX_PAGE} bytes")
    p = Page()
    p.feed(data.decode("utf-8", "replace"))
    p.close()
    if p.cur is not None:
        p.blocks.append(p.cur)
    return p


def pages(site):
    """The relative paths of every `index.html` of the site, sorted; a symbolic link anywhere in
    the site is refused."""
    out = []
    for d, ds, fs in os.walk(site):
        for n in ds + fs:
            if os.path.islink(os.path.join(d, n)):
                raise Refused(f"{os.path.relpath(os.path.join(d, n), site)}: a symbolic link")
        out += [os.path.relpath(os.path.join(d, f), site) for f in fs if f == "index.html"]
    return sorted(out, key=str.encode)


def read_verdict(out):
    """The verdict's theorems: [(module, title, [(full name, theorem)])]. The theorems are the rows
    of OUT/proved-subjects.tsv (every public theorem, those about Lean's own operations included),
    which must be the `{docstring ...}` entries of OUT/ProvedProperties.lean, in that file's order;
    each belongs to the longest module of OUT/proved.tsv that its name starts with, and the groups
    come in proved.tsv's order with its titles."""
    titles = {}
    with open(os.path.join(out, "proved.tsv"), encoding="utf-8") as f:
        for line in f:
            if line.startswith("#") or not line.strip():
                continue
            parts = line.rstrip("\n").split("\t")
            if len(parts) != 4 or not re.fullmatch(r"IdeilProofs(\.[A-Za-z0-9_]+)+", parts[1]):
                raise Refused(f"proved.tsv: a row of another form: {line[:80]!r}")
            if titles.setdefault(parts[1], parts[2]) != parts[2]:
                raise Refused(f"proved.tsv: two titles for {parts[1]}")
    names = []
    with open(os.path.join(out, "proved-subjects.tsv"), encoding="utf-8") as f:
        for line in f:
            if line.startswith("#") or not line.strip():
                continue
            n = line.split("\t", 1)[0]
            if not n.startswith("IdeilProofs.") or n in names:
                raise Refused(f"proved-subjects.tsv: a row of another form: {line[:80]!r}")
            names.append(n)
    with open(os.path.join(out, "ProvedProperties.lean"), encoding="utf-8") as f:
        shown = re.findall(r"^\{docstring (\S+)\}$", f.read(), re.M)
    if sorted(shown) != sorted(names) or len(set(shown)) != len(shown):
        raise Refused("ProvedProperties.lean and proved-subjects.tsv do not list the same theorems")
    groups = {m: (t, []) for m, t in titles.items()}
    for n in shown:
        mods = [m for m in titles if n.startswith(m + ".")]
        if not mods:
            raise Refused(f"the theorem {n} belongs to no module of proved.tsv")
        m = max(mods, key=len)
        groups[m][1].append((n, n[len(m) + 1:]))
    if not names:
        raise Refused("the verdict lists no theorem")
    return [(m, t, ts) for m, (t, ts) in groups.items()]


def doc_title(text):
    """(title, metadata text) of a Verso `#doc (Manual) "..." =>` module's text."""
    m = re.search(r'^#doc \(Manual\) "((?:[^"\\]|\\.)*)" =>\s*\n(%%%\n(.*?)\n%%%)?', text, re.M | re.S)
    if not m:
        return None, ""
    return m.group(1).replace('\\"', '"'), m.group(3) or ""


def page_path(title, meta):
    """The folder Verso writes a part's page into: its `file :=` or the slug of its title."""
    m = re.search(r'^file := "([^"]*)"', meta, re.M)
    return m.group(1) if m else slug(title)


def expected_pages(sources):
    """The pages the committed manual sources say the site has: the root, each part that
    Manual.lean includes, and each chapter a part includes unless the part is never split."""
    def read(mod):
        """(title, metadata, text) of the module mod of the manual."""
        p = os.path.join(sources, *mod.split(".")) + ".lean"
        with open(p, encoding="utf-8") as f:
            text = f.read()
        t, meta = doc_title(text)
        return t, meta, text
    want = ["index.html"]
    _, _, root = read("Manual")
    for m in re.finditer(r"^\{include \d+ ([A-Za-z0-9_.]+)\}", root, re.M):
        t, meta, text = read(m.group(1))
        if t is None:
            continue
        d = page_path(t, meta)
        want.append(f"{d}/index.html")
        if re.search(r"^htmlSplit := \.never", meta, re.M):
            continue
        for m2 in re.finditer(r"^\{include \d+ ([A-Za-z0-9_.]+)\}", text, re.M):
            t2, meta2, _ = read(m2.group(1))
            if t2 is not None:
                want.append(f"{d}/{page_path(t2, meta2)}/index.html")
    return want


def check(site, out, sources):
    """The `check` command's problems, and the group pages and blocks found (for render)."""
    groups = read_verdict(out)
    names = {full: mod for mod, _, ts in groups for full, _ in ts}
    all_pages = pages(site)
    probs = []
    for p in expected_pages(sources):
        if p not in all_pages:
            probs.append(f"the manual has no page {p} (its sources include it)")
    if f"{CHAPTER}/index.html" not in all_pages:
        probs.append(f"the manual has no {CHAPTER} chapter")
    want_len = len(expected_pages(sources))
    if len(all_pages) < want_len:
        probs.append(f"the manual has {len(all_pages)} pages, fewer than the {want_len} its sources give")
    anchors = {f"proved-{slug(m)}": m for m, _, _ in groups}
    group_page, shown, block_ids = {}, {}, {}
    for rel in all_pages:
        page = read_page(os.path.join(site, rel))
        inside = rel.startswith(CHAPTER + "/")
        for i in page.ids:
            if i in anchors:
                if not inside or rel == f"{CHAPTER}/index.html":
                    probs.append(f"{rel}: carries the section anchor of {anchors[i]} outside its group page")
                elif anchors[i] in group_page and group_page[anchors[i]] != rel:
                    probs.append(f"{rel}: a second page for {anchors[i]}")
                else:
                    group_page[anchors[i]] = rel
        for b in page.blocks:
            n = b["name"] or ""
            if not inside:
                if n.startswith("IdeilProofs.") or b["id"].startswith("IdeilProofs___"):
                    probs.append(f"{rel}: shows {n or b['id']} outside the {CHAPTER} chapter")
                continue
            if n not in names:
                probs.append(f"{rel}: shows {n or b['id']!r}, which the verdict does not list")
                continue
            if n in shown:
                probs.append(f"{rel}: shows {n} a second time")
                continue
            shown[n] = rel
            block_ids[n] = b["id"]
            if (b["label"] or "").strip() != "theorem":
                probs.append(f"{rel}: {n} is labelled {b['label']!r}, not theorem")
            if (b["sig"] or "").strip() != n:
                probs.append(f"{rel}: {n} shows the name {b['sig']!r} in its signature")
    for mod, _, _ in groups:
        if mod not in group_page:
            probs.append(f"no page of the {CHAPTER} chapter carries the group {mod}")
    for n, mod in names.items():
        if n not in shown:
            probs.append(f"the verdict's theorem {n} is not shown")
        elif mod in group_page and shown[n] != group_page[mod]:
            probs.append(f"{shown[n]}: shows {n}, which belongs on {group_page[mod]}")
    chapter = {p for p in all_pages if p.startswith(CHAPTER + "/")}
    extra = sorted(chapter - set(group_page.values()) - {f"{CHAPTER}/index.html"}, key=str.encode)
    probs += [f"{p}: a page of the {CHAPTER} chapter that is no group of the verdict" for p in extra]
    return probs, groups, group_page, block_ids


INLINE = re.compile(r"`([^`]+)`|\*([^*\s][^*]*)\*")


def inline(text):
    """The verdict's inline markup (`code`, *emphasis*) as HTML, everything else escaped."""
    out, i = [], 0
    for m in INLINE.finditer(text):
        out.append(html.escape(text[i:m.start()]))
        out.append(f"<code>{html.escape(m.group(1))}</code>" if m.group(1) is not None
                   else f"<em>{html.escape(m.group(2))}</em>")
        i = m.end()
    out.append(html.escape(text[i:]))
    return "".join(out)


def intro(out):
    """The introduction of the chapter as HTML: the text of OUT/ProvedProperties.lean between
    its metadata block and its first group heading (paragraphs and `*` lists)."""
    with open(os.path.join(out, "ProvedProperties.lean"), encoding="utf-8") as f:
        text = f.read()
    m = re.search(r'^#doc \(Manual\) "Proved Properties" =>\s*\n%%%\n.*?\n%%%\n(.*?)^# ', text, re.M | re.S)
    if not m:
        raise Refused("ProvedProperties.lean has no introduction of the expected form")
    blocks, cur = [], []
    for line in m.group(1).split("\n"):
        if not line.strip():
            if cur:
                blocks.append(cur)
            cur = []
        else:
            cur.append(line)
    if cur:
        blocks.append(cur)
    out_html = []
    for b in blocks:
        if b[0].startswith("* "):
            items = []
            for line in b:
                if line.startswith("* "):
                    items.append(line[2:])
                else:
                    items[-1] += " " + line.strip()
            out_html.append("<ul>" + "".join(f"<li>{inline(x)}</li>" for x in items) + "</ul>")
        else:
            out_html.append(f"<p>{inline(' '.join(x.strip() for x in b))}</p>")
    return "\n".join(out_html)


def render_text(out, groups, group_page, block_ids):
    """The chapter's first page (see the module docstring)."""
    n = sum(len(ts) for _, _, ts in groups)
    parts = [
        "<!DOCTYPE html>",
        '<html lang="en"><head><meta charset="utf-8">',
        f'<meta http-equiv="Content-Security-Policy" content="{CSP}">',
        '<meta name="viewport" content="width=device-width, initial-scale=1">',
        "<title>Proved Properties</title>",
        "<style>",
        ":root{color-scheme:light dark;--fg:#1d1d1f;--bg:#fff;--mut:#5f6368;--line:#d0d7de;--link:#0b57d0}",
        "@media (prefers-color-scheme:dark){:root{--fg:#e8eaed;--bg:#1e1f22;--mut:#9aa0a6;"
        "--line:#3c4043;--link:#8ab4f8}}",
        "body{margin:0;background:var(--bg);color:var(--fg);font:16px/1.55 -apple-system,"
        "system-ui,sans-serif}",
        "main{max-width:52rem;margin:0 auto;padding:1.5rem 1rem 4rem}",
        "a{color:var(--link)}code{font:0.92em ui-monospace,Menlo,monospace}",
        "h1{font-size:1.9rem;margin:0.5rem 0 1rem}h2{font-size:1.15rem;margin:2rem 0 0.4rem;"
        "border-bottom:1px solid var(--line);padding-bottom:0.2rem}",
        ".verdict{border:1px solid var(--line);border-radius:6px;padding:0.6rem 0.9rem;color:var(--mut)}",
        "ul.thms{columns:2 20rem;padding-left:1.2rem}ul.thms li{break-inside:avoid}",
        "</style></head><body><main>",
        '<p><a href="../index.html">The IDEiL Manual</a></p>',
        "<h1>Proved Properties</h1>",
        f'<p class="verdict">The release made this page from the verdict of its sealed build. The page '
        f"lists the {n} theorems that the check accepted, in {len(groups)} groups. The page of each "
        "group shows the statement and the docstring of each theorem.</p>",
        intro(out),
    ]
    for mod, title, ts in groups:
        page = group_page[mod][len(CHAPTER) + 1:]
        parts.append(f'<h2><a href="{html.escape(page)}#{html.escape("proved-" + slug(mod))}">'
                     f"{inline(title)}</a></h2>")
        parts.append(f"<p><code>{html.escape(mod)}</code></p><ul class=\"thms\">")
        for full, thm in ts:
            parts.append(f'<li><a href="{html.escape(page)}#{html.escape(block_ids[full])}">'
                         f"<code>{html.escape(thm)}</code></a></li>")
        parts.append("</ul>")
    parts.append("</main></body></html>")
    return "\n".join(parts) + "\n"


def render(site, out, sources):
    """The text render writes, after the check of site passes (Refused otherwise)."""
    probs, groups, group_page, block_ids = check(site, out, sources)
    if probs:
        raise Refused("the manual does not show the verdict: " + "; ".join(probs[:5]))
    return render_text(out, groups, group_page, block_ids)


def selftest():
    """Planted sites: an honest one passes and renders; without the chapter, with a theorem
    removed, with an extra one, with a theorem's shown name altered, with a group's theorem on
    another page, with a proved block outside the chapter and with a missing part each fail."""
    bad = []

    def expect(name, cond):
        """Print one result line; remember a failure."""
        print(("  ok   " if cond else "  FAIL ") + name)
        if not cond:
            bad.append(name)
    with tempfile.TemporaryDirectory(prefix="proved-pages-selftest.") as t:
        out, src = os.path.join(t, "out"), os.path.join(t, "manual")
        os.makedirs(out)
        os.makedirs(os.path.join(src, "Manual"))
        with open(os.path.join(out, "proved.tsv"), "w") as f:
            f.write("# header\nIdeil.A\tIdeilProofs.A\tThe `A` part\ta_one\nIdeil.A\tIdeilProofs.A\tThe `A` part\t"
                    "a_two?\nIdeil.B\tIdeilProofs.B\tThe B part\tb_one\n")
        with open(os.path.join(out, "ProvedProperties.lean"), "w") as f:
            f.write('#doc (Manual) "Proved Properties" =>\n%%%\ntag := "proved-properties"\n%%%\n\n'
                    "IDEiL has *theorems* with `code` & <tags>.\n\n* one\n  more\n* two\n\n# The A part\n"
                    "{docstring IdeilProofs.A.a_one}\n{docstring IdeilProofs.A.a_two?}\n"
                    "{docstring IdeilProofs.A.core_lemma}\n# The B part\n{docstring IdeilProofs.B.b_one}\n")
        with open(os.path.join(out, "proved-subjects.tsv"), "w") as f:
            f.write("# header\nIdeilProofs.A.a_one\tIdeil.A.f\nIdeilProofs.A.a_two?\tIdeil.A.f\n"
                    "IdeilProofs.A.core_lemma\t\nIdeilProofs.B.b_one\tIdeil.B.g\n")
        with open(os.path.join(src, "Manual.lean"), "w") as f:
            f.write('#doc (Manual) "Root" =>\n\n{include 1 Manual.Guide}\n\n{include 1 Manual.ProvedProperties}\n')
        with open(os.path.join(src, "Manual", "Guide.lean"), "w") as f:
            f.write('#doc (Manual) "User Guide" =>\n\n{include 1 Manual.Guide.Start}\n')
        os.makedirs(os.path.join(src, "Manual", "Guide"))
        with open(os.path.join(src, "Manual", "Guide", "Start.lean"), "w") as f:
            f.write('#doc (Manual) "Getting Started" =>\n%%%\nfile := "Start-Here"\n%%%\n')
        with open(os.path.join(src, "Manual", "ProvedProperties.lean"), "w") as f:
            f.write('#doc (Manual) "Proved Properties" =>\n%%%\ntag := "proved-properties"\n%%%\n')

        def block(name, label="theorem", sig=None):
            """A docstring block as Verso renders it."""
            return (f'<div class="namedocs" id="{slug(name)}"><span class="permalink-widget block">'
                    f'<a href="{PERMALINK}{html.escape(name)}">L</a></span><span class="label">{label}</span>'
                    f'<pre class="signature hl lean block"><a href="x"><span class="const token">'
                    f"{html.escape(sig or name)}</span></a> : True</pre><div class=\"text\"><p>doc</p></div></div>")
        honest = {"index.html": "<p>root</p>", "User-Guide/index.html": "", "User-Guide/Start-Here/index.html": "",
                  f"{CHAPTER}/index.html": '<h1 id="proved-properties">P</h1>',
                  f"{CHAPTER}/The-A-part/index.html":
                      f'<section id="proved-{slug("IdeilProofs.A")}">' + block("IdeilProofs.A.a_one")
                      + block("IdeilProofs.A.a_two?") + block("IdeilProofs.A.core_lemma") + "</section>",
                  f"{CHAPTER}/The-B-part/index.html":
                      f'<section id="proved-{slug("IdeilProofs.B")}">' + block("IdeilProofs.B.b_one") + "</section>"}

        def site(name, change):
            """A planted site: honest with change(pages) applied."""
            ps = dict(honest)
            change(ps)
            root = os.path.join(t, name)
            for rel, body in ps.items():
                os.makedirs(os.path.dirname(os.path.join(root, rel)), exist_ok=True)
                with open(os.path.join(root, rel), "w") as f:
                    f.write(f"<!DOCTYPE html><html><body>{body}</body></html>")
            return root
        probs, groups, gp, ids = check(site("honest", lambda p: None), out, src)
        expect("an honest site passes", probs == [])
        page = render_text(out, groups, gp, ids)
        expect("the first page lists the verdict and links into the group pages",
               "<code>a_two?</code>" in page and 'href="The-A-part/index.html#IdeilProofs___A___a_two___"' in page
               and "&lt;tags&gt;" in page and "<em>theorems</em>" in page and "<li>one more</li>" in page)
        expect("the first page holds no script and allows none", "<script" not in page and CSP in page)

        def fails(name, change, word):
            """The check of a planted site fails with a problem containing word."""
            p, _, _, _ = check(site(name, change), out, src)
            expect(f"{name}: refused", any(word in x for x in p))
        fails("no chapter", lambda p: [p.pop(k) for k in list(p) if k.startswith(CHAPTER)], "no Proved-Properties")
        fails("a theorem removed", lambda p: p.update({f"{CHAPTER}/The-B-part/index.html":
                                                        f'<section id="proved-{slug("IdeilProofs.B")}"></section>'}),
              "is not shown")
        fails("an extra theorem", lambda p: p.update({f"{CHAPTER}/The-B-part/index.html":
                                                       p[f"{CHAPTER}/The-B-part/index.html"]
                                                       + block("IdeilProofs.B.b_forged")}), "does not list")
        fails("a theorem's shown name altered", lambda p: p.update({f"{CHAPTER}/The-B-part/index.html":
                                                                     f'<section id="proved-{slug("IdeilProofs.B")}">'
                                                                     + block("IdeilProofs.B.b_one", sig="Other.thm")
                                                                     + "</section>"}), "shows the name")
        fails("a theorem labelled otherwise", lambda p: p.update({f"{CHAPTER}/The-B-part/index.html":
                                                                   f'<section id="proved-{slug("IdeilProofs.B")}">'
                                                                   + block("IdeilProofs.B.b_one", label="axiom")
                                                                   + "</section>"}), "is labelled")
        fails("a theorem on another group's page", lambda p: p.update({
            f"{CHAPTER}/The-A-part/index.html": p[f"{CHAPTER}/The-A-part/index.html"] + block("IdeilProofs.B.b_one"),
            f"{CHAPTER}/The-B-part/index.html": f'<section id="proved-{slug("IdeilProofs.B")}"></section>'}),
              "belongs on")
        fails("a proved block outside the chapter", lambda p: p.update({"User-Guide/index.html":
                                                                         block("IdeilProofs.A.a_one")}),
              "outside the")
        fails("a part of the manual missing", lambda p: p.pop("User-Guide/Start-Here/index.html"), "no page")
        fails("a three-page manual", lambda p: [p.pop(k) for k in list(p) if k not in
                                                ("index.html", "User-Guide/index.html", f"{CHAPTER}/index.html")],
              "fewer than")
        fails("an extra page in the chapter", lambda p: p.update({f"{CHAPTER}/Extra/index.html": "<p>x</p>"}),
              "no group of the verdict")
        fails("unclosed blocks", lambda p: p.update({f"{CHAPTER}/The-B-part/index.html":
                                                      f'<section id="proved-{slug("IdeilProofs.B")}">'
                                                      '<div class="namedocs"><div><div>' + "<div>" * 5000}),
              "is not shown")
    print("proved-pages selftest: " + ("FAIL" if bad else "PASS"))
    return 1 if bad else 0


def main(argv):
    """Parse argv and run the command; returns the exit status."""
    try:
        return run(argv)
    except Refused as e:
        print(f"proved-pages: {e}")
        return 1
    except (OSError, ValueError, KeyError) as e:
        print(f"proved-pages: {type(e).__name__}: {e}")
        return 1


def run(argv):
    """The commands (see the module docstring)."""
    if argv == ["selftest"]:
        return selftest()
    if len(argv) < 2:
        return usage()
    cmd, site = argv[0], argv[1]
    opts = dict(zip(argv[2::2], argv[3::2]))
    if cmd == "check" and len(argv) == 6 and set(opts) == {"--verdict", "--sources"}:
        probs, groups, _, _ = check(site, opts["--verdict"], opts["--sources"])
        for p in probs:
            print(f"proved-pages: {p}")
        if not probs:
            print(f"proved-pages: the manual shows exactly the verdict's {sum(len(t) for _, _, t in groups)} "
                  f"theorems in {len(groups)} groups")
        return 1 if probs else 0
    if cmd == "render" and len(argv) == 8 and set(opts) == {"--verdict", "--sources", "--into"}:
        text = render(site, opts["--verdict"], opts["--sources"])
        fd = os.open(opts["--into"], os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o644)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        print(f"proved-pages: {opts['--into']} written from the verdict")
        return 0
    if cmd == "same" and len(argv) == 8 and set(opts) == {"--verdict", "--sources", "--page"}:
        probs, groups, gp, ids = check(site, opts["--verdict"], opts["--sources"])
        want = render_text(opts["--verdict"], groups, gp, ids) if not probs else None
        fd = os.open(opts["--page"], os.O_RDONLY | os.O_NOFOLLOW)
        with os.fdopen(fd, encoding="utf-8") as f:
            ok = want is not None and f.read() == want
        for p in probs:
            print(f"proved-pages: {p}")
        print("proved-pages: " + ("the chapter's first page is the verdict's" if ok else
                                  "the chapter's first page is not what the verdict gives"))
        return 0 if ok else 1
    return usage()


def usage():
    """Print the usage lines; exit status 2."""
    print(__doc__.split("\n\n")[1], file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
