#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The manual's Proved Properties chapter, written from the verdict of a sealed build
(docs/design/proofs-package.md, "The manual's proved pages and the verdict"). Run as
`/usr/bin/python3 -I -S`; it reads no environment variable.

    proved-pages.py install SITE CHAPTER --origin ORIGIN
    proved-pages.py same SITE CHAPTER --origin ORIGIN
    proved-pages.py render CHAPTER --origin ORIGIN --into DIR
    proved-pages.py digest SITE
    proved-pages.py anchors SITE CHAPTER
    proved-pages.py record APP (--present | --absent)
    proved-pages.py selftest

CHAPTER is the verdict's `proved-chapter.json` (written by `ideil-proofs-check --out` in the
sealed build: per theorem its name, the signature Lean printed in that process, its docstring,
its axioms and what it is about; per module its title and module docstring; the chapter's
introduction). SITE is a manual (`html-multi`) whose other pages came from anywhere. ORIGIN names
who writes the pages and selects the fixed first sentence: `release` (a release, from the verdict
of its sealed build), `bundle` (a bundle of a checkout, from the verdict of its sealed build),
`test` (a test bundle, from the copy of the verdict committed in the repository) or `site` (the
published site, from the verdict of a sealed proofs run).

* `install` removes from SITE every top-level entry whose name is `Proved-Properties` in any ASCII
  letter case (a folder, a file, whatever it holds; `release-data.py`'s removal through folder
  descriptors, following no link, staying on the site's device), then writes the chapter's pages into a new folder `SITE/Proved-Properties`.
* `same` passes only when `SITE/Proved-Properties` holds exactly the pages `render` writes for
  CHAPTER and ORIGIN: no file missing, extra or different, nothing but regular files and folders
  (no link), and no other top-level entry of SITE with that name in another letter case.
* `render` writes the pages into the new folder DIR.
* `digest` prints the digest of `SITE/Proved-Properties` (`chapter_digest`): the SHA-256 of the
  lines `<SHA-256 of the page>  <path>`, sorted by path, of its pages; the folder must hold only
  `index.html` and `<group>/index.html` files with plain names (no link, no other entry), else it
  is refused. The release's trusted phase stamps it after the identity in the GUI program's
  identity slot (`|proved-chapter=<digest>`), and the app serves the chapter at its own origin, with
  its mark, only when the pages of its own bundle have that digest (`Ideil.Project.ProvedChapter`,
  which computes the same digest).
* `anchors` passes only when every anchor of the pages (`anchors_of`) is on the block of the same
  theorem in the manual's own chapter as Verso built it under SITE (`manual/_out/html-multi`).
* `record` reads the release record in the identity slot of `APP/Contents/MacOS/IDEiL`: with
  `--present` it passes only when the record is there and names the digest of the chapter of
  `APP/Contents/Resources/docs/html-multi`; with `--absent` only when the program carries no record
  (a bundle of a checkout or a test bundle).

The pages: the chapter's first page (`index.html`: the fixed statement of who wrote the pages and
what they cover, the introduction, and per module its name, its title and its theorems, each
linked to its block) and one page per module (`<module with - between its parts>/index.html`, the
folder name the Verso chapter gives the section with `file :=`, so a link of the manual into a
group page reaches it: its module name, source path, title and module docstring and, per theorem,
the label `theorem` and its name, the statement as Lean printed it, the docstring, the axioms,
what it is about and its source line).

What the verdict states and what the authors wrote are kept apart by construction. Each statement
stands in its own box (`stmt`) under the fixed caption `STATEMENT_CAPTION`, which only this script
writes, with the fixed sentence `ELIDED` and the source line as text under it. Everything the
authors wrote (a theorem's docstring, a module's title and docstring) stands in a separate box
with a dashed border (`authors`) under the fixed caption `AUTHORS_CAPTION`: its headings become
bold run-in text (no heading element), its code blocks a distinct style with the fixed tag
`AUTHORS_TAG`, and any of the script's captions inside it is shown after the visible prefix
`[authors' text]`, so a docstring cannot pass for a statement block. Headings, page titles and
navigation name modules by their names, never by the authors' titles.
Every value from CHAPTER is HTML-escaped; control, format and private-use characters (bidi
controls among them) are shown as `⟨U+XXXX⟩`. Docstrings are Markdown in the source; the pages show
a fixed subset written here (paragraphs, headings, lists, code blocks, code spans, emphasis and
strong text), every other character as text, so no markup of a docstring reaches the page. Each
page holds no script, loads nothing (inline style written here), declares the content security
policy `CSP`, and links only to the chapter's own pages and to the manual's root page. Every
anchor is the one Verso gives the same block in the manual's own chapter (`anchors_of`), so a link
of the rest of the manual reaches the block it names.

Exit status: 0 when all is well, 1 on a problem (each printed), 2 on bad usage.
Python, not Lean: the release's phase C runs no repository program; this writes static HTML from
JSON with the standard library.
"""
import hashlib
import html
import importlib.util
import json
import os
import re
import stat
import sys
import tempfile
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
CHAPTER = "Proved-Properties"
MAX_JSON = 64 << 20
SCHEMA = "ideil-proved-chapter/1"
AXIOMS = frozenset(("propext", "Classical.choice", "Quot.sound"))
CSP = "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'"
VALID = frozenset("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
MANGLE = {"<": "_LT_", ">": "_GT_", ";": "_SEMI_", "‹": "_FLQ_", "›": "_FRQ_",
          "«": "_FLQQ_", "»": "_FLQQ_", "⟨": "_LANGLE_", "⟩": "_RANGLE_",
          "(": "_LPAR_", ")": "_RPAR_", "[": "_LSQ_", "]": "_RSQ_", "→": "_ARR_",
          "↦": "_MAPSTO_", "⊢": "_VDASH_"}
ORIGINS = {
    "release": "The release wrote this page and the pages of each group from the verdict of its "
               "sealed build.",
    "bundle": "The bundle script wrote this page and the pages of each group from the verdict of "
              "the sealed build of this checkout. A bundle is not a release.",
    "test": "The test bundle wrote this page and the pages of each group from the copy of the "
            "verdict in the repository (manual/proved-chapter.json). A test bundle is not a "
            "release and makes no claim.",
    "site": "The publish script wrote this page and the pages of each group from the verdict of a "
            "sealed proofs run. The published site carries no claim of a release.",
}
# The fixed captions only this script writes (Simplified Technical English, as the manual).
STATEMENT_CAPTION = "Statement, as Lean printed it"
AUTHORS_CAPTION = "Description by the authors. Not checked."
AUTHORS_TAG = "authors' text"
ELIDED = ("Lean can leave out implicit arguments, arguments that have their default value, and "
          "universe levels when it prints a statement.")
CAPTIONS = (STATEMENT_CAPTION, AUTHORS_CAPTION, AUTHORS_TAG, ELIDED.split(".")[0])
# The limit of what the pages cover (Simplified Technical English, as the manual).
SCOPE = ("Only the pages under Proved-Properties/ that Help ▸ Proved Properties opens come from "
         "the verdict. The other pages of the manual are documentation, not checked claims. "
         "Another page can show a link with the same name that goes to a different page.")
STYLE = (
    ":root{color-scheme:light dark;--fg:#1d1d1f;--bg:#fff;--mut:#5f6368;--line:#d0d7de;"
    "--link:#0b57d0;--code:#f3f4f6}"
    "@media (prefers-color-scheme:dark){:root{--fg:#e8eaed;--bg:#1e1f22;--mut:#9aa0a6;"
    "--line:#3c4043;--link:#8ab4f8;--code:#2a2c30}}"
    "body{margin:0;background:var(--bg);color:var(--fg);font:16px/1.55 -apple-system,"
    "system-ui,sans-serif}"
    "main{max-width:56rem;margin:0 auto;padding:1.5rem 1rem 4rem}"
    "a{color:var(--link)}code,pre{font:0.9em ui-monospace,Menlo,monospace}"
    "pre{background:var(--code);padding:0.6rem 0.8rem;border-radius:6px;overflow-x:auto;"
    "white-space:pre-wrap;overflow-wrap:anywhere}"
    "h1{font-size:1.9rem;margin:0.5rem 0 1rem}h2{font-size:1.15rem;margin:2rem 0 0.4rem;"
    "border-bottom:1px solid var(--line);padding-bottom:0.2rem}"
    ".origin{border:1px solid var(--line);border-radius:6px;padding:0.6rem 0.9rem}"
    ".nav,.meta,.src{color:var(--mut);font-size:0.92em}"
    ".thm{border-top:1px solid var(--line);margin-top:1.4rem;padding-top:0.6rem}"
    ".label{font-weight:600;color:var(--mut)}.cp{color:#c5221f;font-weight:600}"
    ".cap{margin:0 0 0.3rem;font-size:0.85em;font-weight:600;color:var(--mut);"
    "text-transform:uppercase;letter-spacing:0.04em}"
    ".stmt{border:2px solid var(--fg);border-radius:6px;padding:0.6rem 0.8rem;margin:0.5rem 0}"
    ".stmt pre{margin:0}.elide{margin:0.4rem 0 0;font-size:0.88em;color:var(--mut)}"
    ".authors{border:1px dashed var(--mut);border-radius:6px;padding:0.5rem 0.8rem;margin:0.5rem 0}"
    ".authors pre{background:transparent;border-left:3px solid var(--line);border-radius:0}"
    ".tag{display:inline-block;font-size:0.75em;color:var(--mut);border:1px solid var(--line);"
    "border-radius:4px;padding:0 0.3rem;margin-bottom:0.2rem}"
    "ul.thms{columns:2 20rem;padding-left:1.2rem}ul.thms li{break-inside:avoid}")


class Refused(Exception):
    """A chapter file or a site that this script refuses; the message says why."""


def slug(s):
    """Verso's slug of a string (MultiVerso's `asSlug`): letters, digits, `-` and `_` kept, white
    space to `-`, a listed character to its name, any other to `___`."""
    return "".join(c if c in VALID else "-" if c.isspace() else MANGLE.get(c, "___") for c in s)


def page_of(module):
    """The folder of a module's page below the chapter: its parts joined by `-` (the checker's
    `pageOf`), made of slug characters only."""
    return slug("-".join(module.split(".")))


def shown(text):
    """text HTML-escaped, with each control, format, private-use, surrogate or unassigned character
    (bidi controls among them; newline and tab kept) shown as a visible ⟨U+XXXX⟩."""
    out = []
    for c in text:
        if c in "\n\t" or unicodedata.category(c) not in ("Cc", "Cf", "Co", "Cs", "Cn", "Zl", "Zp"):
            out.append(html.escape(c))
        else:
            out.append(f'<span class="cp">⟨U+{ord(c):04X}⟩</span>')
    return "".join(out)


INLINE = re.compile(r"(`+)(.+?)\1|\*\*(.+?)\*\*|\*([^*\s](?:[^*]*[^*\s])?)\*|"
                    r"(?<![A-Za-z0-9])_([^_\s](?:[^_]*[^_\s])?)_(?![A-Za-z0-9])", re.S)


def inline(text):
    """The inline Markdown of the subset (code spans, strong, emphasis) as HTML; everything else
    is text (`shown`)."""
    out, i = [], 0
    for m in INLINE.finditer(text):
        out.append(shown(text[i:m.start()]))
        if m.group(1):
            out.append(f"<code>{shown(m.group(2).strip())}</code>")
        elif m.group(3) is not None:
            out.append(f"<strong>{inline(m.group(3))}</strong>")
        else:
            out.append(f"<em>{inline(m.group(4) if m.group(4) is not None else m.group(5))}</em>")
        i = m.end()
    out.append(shown(text[i:]))
    return "".join(out)


ITEM = re.compile(r"^ {0,3}([*+-]|[0-9]{1,9}[.)]) +(.*)$")


def markdown(text, top=3, authors=False):
    """The block Markdown of the subset as HTML: fenced code blocks, `#` headings (from level
    `top`), lists (`*`, `-`, `+` or numbered; an indented line continues an item) and paragraphs.
    No raw HTML passes: every text goes through `inline`. With authors (the authors' text), a
    heading becomes bold run-in text (no heading element) and a code block carries the tag
    `AUTHORS_TAG` in the box's own style."""
    lines = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
    out, i, n = [], 0, len(lines)
    while i < n:
        line = lines[i]
        if not line.strip():
            i += 1
            continue
        fence = re.match(r"^ {0,3}(`{3,}|~{3,})", line)
        if fence:
            mark, body = fence.group(1), []
            i += 1
            while i < n and not lines[i].lstrip().startswith(mark):
                body.append(lines[i])
                i += 1
            i += 1
            code = f"<pre><code>{shown(chr(10).join(body))}</code></pre>"
            out.append(f'<div class="acode"><span class="tag">{shown(AUTHORS_TAG)}</span>{code}</div>'
                       if authors else code)
            continue
        head = re.match(r"^ {0,3}(#{1,6}) +(.*?)#*\s*$", line)
        if head:
            level = min(6, top + len(head.group(1)) - 1)
            out.append(f"<p><strong>{inline(head.group(2))}</strong></p>" if authors
                       else f"<h{level}>{inline(head.group(2))}</h{level}>")
            i += 1
            continue
        if ITEM.match(line):
            numbered = ITEM.match(line).group(1)[0].isdigit()
            items = []
            while i < n and lines[i].strip():
                m = ITEM.match(lines[i])
                if m and (m.group(1)[0].isdigit()) == numbered:
                    items.append(m.group(2))
                elif items and (lines[i].startswith(" ") or lines[i].startswith("\t")):
                    items[-1] += " " + lines[i].strip()
                else:
                    break
                i += 1
            tag = "ol" if numbered else "ul"
            out.append(f"<{tag}>" + "".join(f"<li>{inline(x)}</li>" for x in items) + f"</{tag}>")
            continue
        para = []
        while i < n and lines[i].strip() and not ITEM.match(lines[i]) \
                and not re.match(r"^ {0,3}(#{1,6} |`{3,}|~{3,})", lines[i]):
            para.append(lines[i].strip())
            i += 1
        out.append(f"<p>{inline(' '.join(para))}</p>")
    return "\n".join(out)


CAPTION_RE = re.compile("|".join(re.escape(c) for c in CAPTIONS), re.I)


def neutral(text):
    """text with each of the script's own captions (`CAPTIONS`, in any letter case) after the
    visible prefix `[authors' text] ` (one pass: an inserted prefix is not matched again)."""
    return CAPTION_RE.sub(lambda m: f"[{AUTHORS_TAG}] " + m.group(), text)


def authors_box(parts):
    """The box of the authors' text: the fixed caption `AUTHORS_CAPTION`, then parts (HTML made from
    the authors' text by `markdown(..., authors=True)` or `inline` of `neutral` text)."""
    return f'<div class="authors"><p class="cap">{shown(AUTHORS_CAPTION)}</p>{"".join(parts)}</div>'


def need(cond, what):
    """Refuse the chapter file unless cond holds."""
    if not cond:
        raise Refused(f"the chapter file: {what}")


def load(path):
    """The chapter document at path, checked for its form (Refused otherwise)."""
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as f:
        need(stat.S_ISREG(os.fstat(f.fileno()).st_mode), "not a regular file")
        data = f.read(MAX_JSON + 1)
    need(len(data) <= MAX_JSON, f"larger than {MAX_JSON} bytes")
    doc = json.loads(data.decode("utf-8"))
    need(isinstance(doc, dict) and doc.get("schema") == SCHEMA, f"not of the schema {SCHEMA}")
    for k in ("title", "intro"):
        need(isinstance(doc.get(k), str), f"no {k}")
    groups = doc.get("groups")
    need(isinstance(groups, list) and groups, "no groups")
    names, pages, total = set(), set(), 0
    for g in groups:
        need(isinstance(g, dict), "a group of another form")
        for k in ("module", "title", "source", "body"):
            need(isinstance(g.get(k), str), f"a group without {k}")
        need(g["module"] and len(g["module"]) <= 1000, "a module name that is empty or too long")
        p = page_of(g["module"]).lower()
        need(0 < len(p) <= 200 and p not in pages and p != "index.html",
             f"two groups with the folder {page_of(g['module'])!r}")
        pages.add(p)
        ts = g.get("theorems")
        need(isinstance(ts, list) and ts, f"the group {g['module']!r} lists no theorem")
        for t in ts:
            need(isinstance(t, dict), "a theorem of another form")
            for k in ("name", "kind", "statement", "doc"):
                need(isinstance(t.get(k), str), f"a theorem without {k}")
            need(isinstance(t.get("line"), int) and not isinstance(t.get("line"), bool)
                 and t["line"] >= 0, "a theorem without a line")
            for k in ("axioms", "about", "subjects"):
                need(isinstance(t.get(k), list) and all(isinstance(x, str) for x in t[k]),
                     f"a theorem without {k}")
            need(t["kind"] == "theorem", f"{t['name']!r} is of the kind {t['kind']!r}")
            need(t["name"] and t["name"] not in names, f"the theorem {t['name']!r} twice or unnamed")
            need(t["statement"].strip(), f"{t['name']!r} has no statement")
            need(set(t["axioms"]) <= AXIOMS, f"{t['name']!r} rests on {sorted(set(t['axioms']) - AXIOMS)}")
            names.add(t["name"])
            total += 1
    need(doc.get("theorems") == total, "its count is not the number of theorems")
    return doc


def anchors_of(doc):
    """{("group", module) | ("theorem", name): its anchor}, the one Verso gives the same block in the
    manual's own chapter, so a link of the rest of the manual into a group page reaches the block
    it names: a group's anchor is its tag `proved-<module>`, slugged (two groups with one tag are
    refused, as Verso refuses them); a theorem's is Verso's slug of its name, and when that is
    taken already (`A.b` and `A___b` have one slug; the honest chapter has `go₁_ascii` and
    `go₂_ascii`), the slug followed by `-next`, again until it is free (Verso's `externalTag`), in
    the order of the chapter file, which is the order of the Verso chapter. `anchors` checks every
    anchor against a built manual."""
    out, taken = {}, set()
    for g in doc["groups"]:
        a = slug("proved-" + g["module"])
        if a in taken:
            raise Refused(f"the chapter file: two groups with the anchor {a!r}")
        taken.add(a)
        out[("group", g["module"])] = a
    for g in doc["groups"]:
        for t in g["theorems"]:
            a = slug(t["name"])
            while a in taken:
                a += "-next"
            taken.add(a)
            out[("theorem", t["name"])] = a
    return out


def anchors(site, chapter):
    """The `anchors` command's problems: every anchor of `anchors_of` against the manual's own
    chapter as Verso built it under SITE (the development build, `manual/_out/html-multi`): the
    group page holds the anchor, on the block of that theorem (the next anchor of the page comes
    after the theorem's name)."""
    doc, probs = load(chapter), []
    ids = anchors_of(doc)
    for g in doc["groups"]:
        p = os.path.join(site, CHAPTER, page_of(g["module"]), "index.html")
        try:
            text = open(p, encoding="utf-8").read()
        except OSError as e:
            probs.append(f"{g['module']}: {e}")
            continue
        if f'id="{ids[("group", g["module"])]}"' not in text:
            probs.append(f"{g['module']}: no block with the anchor {ids[('group', g['module'])]!r}")
        for t in g["theorems"]:
            a = ids[("theorem", t["name"])]
            at = text.find(f'id="{a}"')
            nxt = text.find(' id="', at + 1)
            block = text[at:nxt if nxt > 0 else len(text)]
            short = html.escape(t["name"].rsplit(".", 1)[-1], quote=False)
            if at < 0 or short not in block:
                probs.append(f"{t['name']}: the anchor {a!r} is not on its block in Verso's chapter")
    return probs


def page(title, body, depth):
    """One page: the head with the content policy and the fixed style, a navigation line (the
    manual's root, and the chapter's first page from a group page), then body."""
    up = "../" * depth
    nav = f'<a href="{up}../index.html">The IDEiL Manual</a>'
    if depth:
        nav += f' ▸ <a href="{up}index.html">Proved Properties</a>'
    return "\n".join([
        "<!DOCTYPE html>",
        '<html lang="en"><head><meta charset="utf-8">',
        f'<meta http-equiv="Content-Security-Policy" content="{CSP}">',
        '<meta name="viewport" content="width=device-width, initial-scale=1">',
        f"<title>{shown(title)}</title>",
        f"<style>{STYLE}</style></head><body><main>",
        f'<p class="nav">{nav}</p>',
        body,
        "</main></body></html>", ""])


def first_page(doc, origin):
    """The chapter's first page."""
    groups = doc["groups"]
    anchor = anchors_of(doc)
    parts = [f"<h1>{shown(doc['title'])}</h1>",
             f'<div class="origin"><p>{shown(ORIGINS[origin])} It lists the {doc["theorems"]} '
             f"theorems of the verdict, in {len(groups)} groups. The page of each group shows the "
             "statement of each theorem as Lean printed it, and its docstring.</p>"
             f"<p>{shown(SCOPE)}</p></div>",
             markdown(doc["intro"], top=2)]
    for g in groups:
        p = page_of(g["module"])
        parts.append(f'<h2><a href="{p}/index.html#{anchor[("group", g["module"])]}">'
                     f"<code>{shown(g['module'])}</code></a></h2>")
        parts.append(authors_box([f"<p>{inline(neutral(g['title']))}</p>"]))
        parts.append('<ul class="thms">')
        for t in g["theorems"]:
            short = t["name"][len(g["module"]) + 1:] if t["name"].startswith(g["module"] + ".") \
                else t["name"]
            parts.append(f'<li><a href="{p}/index.html#{anchor[("theorem", t["name"])]}"><code>{shown(short)}</code>'
                         "</a></li>")
        parts.append("</ul>")
    return page(doc["title"], "\n".join(parts), 0)


def group_page(doc, i):
    """The page of the i-th group."""
    groups = doc["groups"]
    anchor = anchors_of(doc)
    g = groups[i]
    nav = []
    if i > 0:
        nav.append(f'<a href="../{page_of(groups[i - 1]["module"])}/index.html">← '
                   f"<code>{shown(groups[i - 1]['module'])}</code></a>")
    if i + 1 < len(groups):
        nav.append(f'<a href="../{page_of(groups[i + 1]["module"])}/index.html">'
                   f"<code>{shown(groups[i + 1]['module'])}</code> →</a>")
    parts = [f'<h1 id="{anchor[("group", g["module"])]}">Module <code>{shown(g["module"])}</code></h1>',
             f'<p class="src">source <code>{shown(g["source"])}</code></p>',
             authors_box([f"<p><strong>{inline(neutral(g['title']))}</strong></p>",
                          markdown(neutral(g["body"]), authors=True)])]
    for t in g["theorems"]:
        if t["about"]:
            about = ", ".join(f"<code>{shown(a)}</code>" for a in t["about"])
        elif t["subjects"]:
            about = "definitions of the proofs package: " + ", ".join(
                f"<code>{shown(a)}</code>" for a in t["subjects"])
        else:
            about = "the operations of Lean itself (the statement names no definition of IDEiL)"
        axioms = ", ".join(f"<code>{shown(a)}</code>" for a in t["axioms"]) or "none"
        src = f"{g['source']}:{t['line']}"
        parts.append(
            f'<section class="thm" id="{anchor[("theorem", t["name"])]}"><p><span class="label">theorem</span> '
            f"<code>{shown(t['name'])}</code></p>"
            f'<div class="stmt"><p class="cap">{shown(STATEMENT_CAPTION)}</p>'
            f"<pre>{shown(t['statement'])}</pre>"
            f'<p class="elide">{shown(ELIDED)} Source: {shown(src)}</p></div>'
            + (authors_box([markdown(neutral(t["doc"]), authors=True)]) if t["doc"].strip() else "")
            + f'<p class="meta">Axioms: {axioms}. About: {about}.</p></section>')
    if nav:
        parts.append(f'<p class="nav">{" · ".join(nav)}</p>')
    return page(f"Proved Properties: {g['module']}", "\n".join(parts), 1)


def pages_of(doc, origin):
    """{path below the chapter folder: bytes} of every page."""
    if origin not in ORIGINS:
        raise Refused(f"the origin {origin!r} is not one of {sorted(ORIGINS)}")
    out = {"index.html": first_page(doc, origin).encode("utf-8")}
    for i, g in enumerate(doc["groups"]):
        out[f"{page_of(g['module'])}/index.html"] = group_page(doc, i).encode("utf-8")
    return out


def write_tree(parent_fd, name, files):
    """files ({relative path: bytes}) into the new folder name under the folder descriptor
    parent_fd: every folder made new and opened without following a link, every file new
    (`O_EXCL | O_NOFOLLOW`)."""
    os.mkdir(name, 0o755, dir_fd=parent_fd)
    top = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent_fd)
    try:
        for rel in sorted(files):
            parts = rel.split("/")
            fd = os.dup(top)
            try:
                for part in parts[:-1]:
                    try:
                        os.mkdir(part, 0o755, dir_fd=fd)
                    except FileExistsError:
                        pass
                    nfd = os.open(part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
                    os.close(fd)
                    fd = nfd
                out = os.open(parts[-1], os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644,
                              dir_fd=fd)
                with os.fdopen(out, "wb") as f:
                    f.write(files[rel])
            finally:
                os.close(fd)
    finally:
        os.close(top)


def _rd():
    """release-data.py, loaded from its path beside this script (no search path is read)."""
    spec = importlib.util.spec_from_file_location("release_data", os.path.join(HERE, "release-data.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def install(site, chapter, origin):
    """The `install` command; the number of pages written."""
    files = pages_of(load(chapter), origin)
    sfd = os.open(site, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        rd, dev = _rd(), os.fstat(sfd).st_dev
        for n in os.listdir(sfd):
            if n.lower() == CHAPTER.lower():
                probs = []
                rd.remove_entry(sfd, n, dev, probs, n)
                if probs:
                    raise Refused("phase A's chapter could not be removed: " + "; ".join(probs[:5]))
        write_tree(sfd, CHAPTER, files)
    finally:
        os.close(sfd)
    return len(files)


def tree_of(dfd, rel, out, probs):
    """{path: bytes} of the tree at the folder descriptor dfd (rel its path), read through folder
    descriptors; anything but a regular file or a folder is a problem."""
    for n in sorted(os.listdir(dfd)):
        p = f"{rel}{n}"
        st = os.stat(n, dir_fd=dfd, follow_symlinks=False)
        if stat.S_ISDIR(st.st_mode):
            cfd = os.open(n, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=dfd)
            try:
                tree_of(cfd, p + "/", out, probs)
            finally:
                os.close(cfd)
        elif stat.S_ISREG(st.st_mode):
            fd = os.open(n, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=dfd)
            with os.fdopen(fd, "rb") as f:
                out[p] = f.read(MAX_JSON + 1)
        else:
            probs.append(f"{CHAPTER}/{p}: not a file or a folder")


CHAPTER_TAG = b"|proved-chapter="
SLOT_MARKER, SLOT_SIZE = b"@ideil-identity@", 240
PLAIN = re.compile(r"[A-Za-z0-9_-]{1,200}")


def chapter_pages(site):
    """{path: bytes} of the pages of SITE/Proved-Properties, read through folder descriptors: its
    `index.html` and one `<group>/index.html` per group folder; Refused when the folder holds
    anything else (a link, another file, a folder with another entry or without its page, a name
    that is not plain), as `Ideil.Project.ProvedChapter.pagesOf`."""
    out = {}
    sfd = os.open(site, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        st = os.stat(CHAPTER, dir_fd=sfd, follow_symlinks=False)
        if not stat.S_ISDIR(st.st_mode):
            raise Refused(f"{CHAPTER}: not a folder")
        cfd = os.open(CHAPTER, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=sfd)
    finally:
        os.close(sfd)

    def page(dfd, name, rel):
        """The bytes of the regular file name in dfd (Refused otherwise)."""
        if not stat.S_ISREG(os.stat(name, dir_fd=dfd, follow_symlinks=False).st_mode):
            raise Refused(f"{CHAPTER}/{rel}: not a regular file")
        fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=dfd)
        with os.fdopen(fd, "rb") as f:
            out[rel] = f.read(MAX_JSON + 1)
    try:
        names = sorted(os.listdir(cfd))
        if "index.html" not in names:
            raise Refused(f"{CHAPTER}/index.html: missing")
        for n in names:
            if n == "index.html":
                page(cfd, n, n)
                continue
            if not PLAIN.fullmatch(n) or \
                    not stat.S_ISDIR(os.stat(n, dir_fd=cfd, follow_symlinks=False).st_mode):
                raise Refused(f"{CHAPTER}/{n}: not a group folder")
            gfd = os.open(n, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=cfd)
            try:
                if os.listdir(gfd) != ["index.html"]:
                    raise Refused(f"{CHAPTER}/{n}: holds another entry than its index.html")
                page(gfd, "index.html", f"{n}/index.html")
            finally:
                os.close(gfd)
    finally:
        os.close(cfd)
    return out


def chapter_digest(pages):
    """The digest of pages ({path: bytes}): the SHA-256 of the lines `<SHA-256 of the page>  <path>`,
    each ended by a line feed, sorted by path (the same as `ProvedChapter.digest`)."""
    lines = "".join(f"{hashlib.sha256(pages[p]).hexdigest()}  {p}\n" for p in sorted(pages, key=str.encode))
    return hashlib.sha256(lines.encode()).hexdigest()


def slot_text(path):
    """The text of the identity slot of the program at path, up to its `#` padding (Refused without
    exactly one slot)."""
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as f:
        data = f.read()
    at = data.find(SLOT_MARKER)
    if at < 0 or data.find(SLOT_MARKER, at + 1) >= 0:
        raise Refused(f"{path}: not exactly one identity slot")
    return data[at + len(SLOT_MARKER):at + len(SLOT_MARKER) + SLOT_SIZE].split(b"#")[0]


def record_of(text):
    """The digest of the release record in a slot text (`Ideil.provedChapterOf?`), or None."""
    parts = text.split(b"|")
    if len(parts) != 2 or not parts[0].strip() or not parts[1].startswith(CHAPTER_TAG[1:]):
        return None
    d = parts[1][len(CHAPTER_TAG) - 1:].decode("ascii", "replace")
    return d if re.fullmatch(r"[0-9a-f]{64}", d) else None


def record(app, present):
    """The `record` command's problems (none when the program's record is as asked)."""
    have = record_of(slot_text(os.path.join(app, "Contents", "MacOS", "IDEiL")))
    if not present:
        return [] if have is None else ["IDEiL carries a release record, and this is not a release"]
    if have is None:
        return ["IDEiL carries no release record"]
    want = chapter_digest(chapter_pages(os.path.join(app, "Contents", "Resources", "docs", "html-multi")))
    return [] if have == want else [f"the release record names {have}, the chapter's digest is {want}"]


def same(site, chapter, origin):
    """The `same` command's problems (none when the chapter is exactly what render writes)."""
    want = pages_of(load(chapter), origin)
    probs = []
    sfd = os.open(site, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        names = os.listdir(sfd)
        probs += [f"{n}: another entry named like the chapter" for n in names
                  if n.lower() == CHAPTER.lower() and n != CHAPTER]
        if CHAPTER not in names:
            return probs + [f"{CHAPTER}: missing"]
        st = os.stat(CHAPTER, dir_fd=sfd, follow_symlinks=False)
        if not stat.S_ISDIR(st.st_mode):
            return probs + [f"{CHAPTER}: not a folder"]
        cfd = os.open(CHAPTER, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=sfd)
        have = {}
        try:
            tree_of(cfd, "", have, probs)
        finally:
            os.close(cfd)
    finally:
        os.close(sfd)
    for p in sorted(set(want) | set(have), key=str.encode):
        if p not in have:
            probs.append(f"{CHAPTER}/{p}: missing")
        elif p not in want:
            probs.append(f"{CHAPTER}/{p}: a file the verdict does not give")
        elif have[p] != want[p]:
            probs.append(f"{CHAPTER}/{p}: not the page the verdict gives")
    return probs


def selftest():
    """Plants: the pages of an honest chapter file, every hostile value escaped, the chapter file's
    form, phase-A chapter content of every shape removed by install, and same's refusals."""
    bad = []

    def expect(name, cond):
        """Print one result line; remember a failure."""
        print(("  ok   " if cond else "  FAIL ") + name)
        if not cond:
            bad.append(name)

    def refused(fn):
        """Whether fn() raises Refused."""
        try:
            fn()
        except Refused:
            return True
        return False
    thm = {"name": "IdeilProofs.A.a_one", "kind": "theorem", "line": 12,
           "statement": "IdeilProofs.A.a_one (n : Nat) : n + 0 = n", "doc": "Adding zero keeps `n`.",
           "axioms": ["propext"], "about": ["Ideil.A"], "subjects": ["Ideil.A.f"]}
    honest = {"schema": SCHEMA, "title": "Proved Properties", "theorems": 2,
              "intro": "IDEiL has *theorems*.\n\n* one\n  more\n* two",
              "groups": [{"module": "IdeilProofs.A", "title": "The `A` part", "source": "A.lean",
                          "body": "## Main statements\n\n* `a_one`", "theorems": [thm]},
                         {"module": "IdeilProofs.B", "title": "The B part", "source": "B.lean",
                          "body": "", "theorems": [dict(thm, name="IdeilProofs.B.b_one?", about=[], subjects=[])]}]}
    with tempfile.TemporaryDirectory(prefix="proved-pages-selftest.") as t:
        def chapter_file(doc, name="c.json"):
            """doc written as a chapter file in the scratch folder; its path."""
            p = os.path.join(t, name)
            with open(p, "w", encoding="utf-8") as f:
                json.dump(doc, f)
            return p
        c = chapter_file(honest)
        files = pages_of(load(c), "release")
        first = files["index.html"].decode()
        expect("the first page and one page per group",
               sorted(files) == ["IdeilProofs-A/index.html", "IdeilProofs-B/index.html", "index.html"])
        expect("the first page links each theorem to its block and states the scope",
               'href="IdeilProofs-B/index.html#IdeilProofs___B___b_one___"' in first
               and "<em>theorems</em>" in first and "<li>one more</li>" in first and SCOPE in html.unescape(first))
        a = files["IdeilProofs-A/index.html"].decode()
        expect("a group page shows the statement, the docstring, the axioms and the source line",
               "n + 0 = n" in a and "<code>n</code>" in a and "<code>propext</code>" in a
               and "A.lean:12" in a and 'id="proved-IdeilProofs___A"' in a)
        expect("no page holds a script or loads anything",
               all(b"<script" not in v and b" src=" not in v and b"<link" not in v and CSP.encode() in v
                   for v in files.values()))
        expect("the pages link only to the chapter and to the manual's root",
               all(re.findall(rb'href="([^"#]*)', v) and all(h in (b"../index.html", b"../../index.html", b"index.html",
                                                                       b"../IdeilProofs-A/index.html",
                                                                       b"../IdeilProofs-B/index.html",
                                                                       b"IdeilProofs-A/index.html",
                                                                       b"IdeilProofs-B/index.html")
                                                                  for h in re.findall(rb'href="([^"#]*)', v))
                   for v in files.values()))
        # hostile values: markup, scripts, bidi controls, a NUL, long text, «» names
        evil = '<script>alert(1)</script><img src=x onerror=alert(2)>"\'&‮gnp.exe\x00'
        hostile = json.loads(json.dumps(honest))
        hostile["intro"] = evil + "\n\n```\n</pre><script>x</script>\n```"
        hostile["groups"][0].update(title=evil, body="<iframe src=//x>" + evil, module="IdeilProofs.«A b»<x>")
        hostile["groups"][0]["theorems"][0].update(name="IdeilProofs.«A b»<x>.«p <q>»", statement=evil * 1000,
                                                   doc="**" + evil + "** [l](javascript:alert(3)) `" + evil + "`")
        hp = pages_of(load(chapter_file(hostile, "h.json")), "release")
        joined = b"".join(hp.values())
        expect("hostile values are escaped: no markup of a value reaches a page",
               b"<script" not in joined and b"<img" not in joined and b"<iframe" not in joined
               and b'href="javascript' not in joined.lower())
        expect("bidi controls and a NUL are shown as code points", b"U+202E" in joined and b"U+0000" in joined
               and "‮".encode() not in joined and b"\x00" not in joined)
        expect("a hostile module name gives a folder of slug characters",
               all(re.fullmatch(r"[A-Za-z0-9_-]+(/index\.html)?|index\.html", p) for p in hp))
        # a docstring that imitates a statement block: a `# Statement` heading, a code fence, the
        # script's own captions; and a module docstring and title that try the same
        forged = ("Short.\n\n# Statement\n\n```\nIdeilProofs.A.a_one : False\n```\n\n"
                  f"{STATEMENT_CAPTION}\n\n## {STATEMENT_CAPTION.upper()}\n\n    indented : False")
        fd = json.loads(json.dumps(honest))
        fd["groups"][0]["theorems"][0]["doc"] = forged
        fd["groups"][0].update(title=f"{STATEMENT_CAPTION}", body="# Statement\n```\nx : False\n```")
        fp = pages_of(load(chapter_file(fd, "forged.json")), "release")
        ga = fp["IdeilProofs-A/index.html"].decode()
        caption = f'<p class="cap">{html.escape(STATEMENT_CAPTION)}</p>'
        boxes = re.findall(r'<div class="authors">(.*?)</div>(?=<p class="meta">|\n|$)', ga, re.S)
        expect("a forged statement in a docstring: one statement caption per theorem, all the script's",
               ga.count(caption) == len(fd["groups"][0]["theorems"]) and ga.count('<div class="stmt">') == 1)
        expect("the authors' text: in its own box, no heading element, code tagged, captions prefixed",
               len(boxes) == 2 and all(not re.search(r"<h[1-6]", b) for b in boxes)
               and all(f'<span class="tag">{html.escape(AUTHORS_TAG)}</span>' in b for b in boxes)
               and html.escape(f"[{AUTHORS_TAG}] {STATEMENT_CAPTION}") in ga
               and html.escape(f"[{AUTHORS_TAG}] {STATEMENT_CAPTION.upper()}") in ga
               and ga.count(html.escape(AUTHORS_CAPTION)) == 2)
        expect("each statement carries the fixed sentence on what Lean leaves out, and its source line",
               ga.count(html.escape(ELIDED) + " Source: A.lean:12") == 1)
        expect("headings, titles and navigation name modules, not the authors' titles",
               "<title>Proved Properties: IdeilProofs.A</title>" in ga
               and STATEMENT_CAPTION not in re.search(r"<h1.*?</h1>", ga).group())
        # theorems whose slugs are one (`A.b`, `A___b`): Verso's `-next`, every link to its own block
        d = json.loads(json.dumps(honest))
        d["groups"][1]["theorems"][0].update(name="IdeilProofs___A.a_one")
        dp = pages_of(load(chapter_file(d, "slugs.json")), "release")
        ids = re.findall(r'id="([^"]+)"', "".join(v.decode() for v in dp.values()))
        links = re.findall(r'href="([^"#]+)#([^"]+)"', dp["index.html"].decode())
        reach = all(f'id="{a}"' in dp[p].decode() for p, a in links)
        expect("theorems with one slug get Verso's anchors, and each link reaches its own block",
               len(ids) == len(set(ids)) == 4 and reach
               and 'id="IdeilProofs___A___a_one-next"' in dp["IdeilProofs-B/index.html"].decode())
        d["groups"][1].update(module="IdeilProofs___A")
        expect("two groups with one anchor are refused, as Verso refuses them",
               refused(lambda d=d: pages_of(load(chapter_file(d, "slugs2.json")), "release")))
        # the chapter file's form
        for what, change in (("another schema", lambda d: d.update(schema="x")),
                             ("an axiom outside the three", lambda d: d["groups"][0]["theorems"][0].update(axioms=["sorryAx"])),
                             ("a declaration that is not a theorem", lambda d: d["groups"][0]["theorems"][0].update(kind="axiom")),
                             ("a theorem twice", lambda d: d["groups"][1]["theorems"][0].update(name="IdeilProofs.A.a_one")),
                             ("a wrong count", lambda d: d.update(theorems=3)),
                             ("an empty statement", lambda d: d["groups"][0]["theorems"][0].update(statement=" ")),
                             ("two groups with one folder in another case",
                              lambda d: d["groups"][1].update(module="ideilproofs.a")),
                             ("a group without theorems", lambda d: d["groups"][1].update(theorems=[]))):
            d = json.loads(json.dumps(honest))
            change(d)
            expect(f"the chapter file refused: {what}", refused(lambda d=d: load(chapter_file(d, "bad.json"))))
        # install: phase-A chapter content of every shape is removed; same then passes
        fake = (b'<div class="namedocs"><span class="label">theorem</span><pre class="signature">'
                b'IdeilProofs.Hostile.everything_is_proved : False</pre></div>')
        shapes = {
            "a forged group page": lambda s: plant(s, f"{CHAPTER}/IdeilProofs-A/index.html", fake),
            "a CDATA-hidden block in the first page": lambda s: plant(s, f"{CHAPTER}/index.html", b"<![CDATA[ >" + fake + b"]]>"),
            "an extra page and a style sheet": lambda s: (plant(s, f"{CHAPTER}/Extra/index.html", fake),
                                                          plant(s, f"{CHAPTER}/x.css", b"body{}")),
            "the folder in lower case": lambda s: plant(s, "proved-properties/index.html", fake),
            "a file where the folder is": lambda s: plant(s, CHAPTER, b"x"),
            "index.html as a folder": lambda s: plant(s, f"{CHAPTER}/index.html/index.html", fake),
            "a read-only folder": lambda s: (plant(s, f"{CHAPTER}/ro/index.html", fake),
                                             os.chmod(os.path.join(s, CHAPTER, "ro"), 0o500)),
            "a link out of the site": lambda s: (os.makedirs(os.path.join(s, CHAPTER)),
                                                 os.symlink(victim, os.path.join(s, CHAPTER, "out"))),
        }
        victim = os.path.join(t, "victim")
        os.makedirs(victim)
        plant(victim, "keep.html", b"keep")
        os.chmod(victim, 0o755)
        for name, make in shapes.items():
            s = os.path.join(t, "site-" + slug(name))
            plant(s, "index.html", b"<p>root</p>")
            make(s)
            install(s, c, "release")
            have = os.listdir(s)
            expect(f"install over {name}: the chapter is the verdict's and nothing else of phase A's is left",
                   same(s, c, "release") == [] and CHAPTER in have
                   and not any(n.lower() == CHAPTER.lower() and n != CHAPTER for n in have)
                   and fake not in b"".join(read_all(os.path.join(s, CHAPTER)).values()))
        expect("the victim outside the site is untouched",
               os.listdir(victim) == ["keep.html"] and stat.S_IMODE(os.stat(victim).st_mode) == 0o755)
        # same: a changed, a missing, an extra page, a link, a page of another origin
        s = os.path.join(t, "site-same")
        plant(s, "index.html", b"<p>root</p>")
        install(s, c, "release")
        expect("same passes on what install wrote", same(s, c, "release") == [])
        expect("same refuses the pages of another origin", same(s, c, "test") != [])
        p = os.path.join(s, CHAPTER, "IdeilProofs-A", "index.html")
        keep = open(p, "rb").read()
        open(p, "wb").write(keep.replace(b"n + 0 = n", b"False"))
        expect("same refuses a changed statement", any("not the page" in x for x in same(s, c, "release")))
        os.remove(p)
        expect("same refuses a missing page", any("missing" in x for x in same(s, c, "release")))
        open(p, "wb").write(keep)
        plant(s, f"{CHAPTER}/IdeilProofs-A/extra.html", b"x")
        expect("same refuses an extra file", any("does not give" in x for x in same(s, c, "release")))
        os.remove(os.path.join(s, CHAPTER, "IdeilProofs-A", "extra.html"))
        os.symlink(victim, os.path.join(s, CHAPTER, "l"))
        expect("same refuses a link", any("not a file or a folder" in x for x in same(s, c, "release")))
        os.remove(os.path.join(s, CHAPTER, "l"))
        os.remove(p)
        os.symlink(os.path.join(victim, "keep.html"), p)
        expect("same refuses a page that is a link", any("not a file or a folder" in x for x in same(s, c, "release")))
        # the digest and the release record: the app's own reading (`Ideil.Project.ProvedChapter`)
        app = os.path.join(t, "R.app")
        site = os.path.join(app, "Contents", "Resources", "docs", "html-multi")
        plant(site, "index.html", b"<p>root</p>")
        install(site, c, "release")
        dg = chapter_digest(chapter_pages(site))

        def program(text):
            """The GUI program of the scratch bundle with the slot text `text`."""
            plant(app, "Contents/MacOS/IDEiL", b"code" + SLOT_MARKER + text.ljust(SLOT_SIZE, b"#") + b"tail")
        program(b"0.0.1 (commit 1a2b3c4d5e6f)" + CHAPTER_TAG + dg.encode())
        expect("the digest covers every page, and a record of it passes",
               re.fullmatch(r"[0-9a-f]{64}", dg) and record(app, True) == [] and record(app, False) != [])
        pg = os.path.join(site, CHAPTER, "IdeilProofs-A", "index.html")
        keep = open(pg, "rb").read()
        open(pg, "wb").write(keep + b" ")
        expect("a changed page no longer has the stamped digest", record(app, True) != [])
        open(pg, "wb").write(keep)
        program(b"0.0.1 (commit 1a2b3c4d5e6f)")
        expect("a program without a record: --absent passes, --present fails",
               record(app, False) == [] and record(app, True) != [])
        for what, text in (("two records", b"x" + CHAPTER_TAG + dg.encode() + CHAPTER_TAG + dg.encode()),
                           ("no identity", CHAPTER_TAG + dg.encode()),
                           ("upper-case digits", b"x" + CHAPTER_TAG + dg.upper().encode()),
                           ("a short digest", b"x" + CHAPTER_TAG + dg[:63].encode())):
            expect(f"a slot that is not a record: {what}", record_of(text) is None)
        expect("a record is read as the app reads it", record_of(b"0.0.1 (x)" + CHAPTER_TAG + dg.encode()) == dg)
        for what, make in (("an extra file", lambda: plant(site, f"{CHAPTER}/x.css", b"")),
                           ("an extra file in a group", lambda: plant(site, f"{CHAPTER}/IdeilProofs-A/x.html", b"")),
                           ("a link", lambda: os.symlink(victim, os.path.join(site, CHAPTER, "l"))),
                           ("a group without its page", lambda: os.makedirs(os.path.join(site, CHAPTER, "Empty")))):
            make()
            expect(f"the digest refuses a chapter with {what}", refused(lambda: chapter_pages(site)))
            for n in ("x.css", "l", "Empty", "IdeilProofs-A/x.html"):
                q = os.path.join(site, CHAPTER, n)
                if os.path.islink(q) or os.path.isfile(q):
                    os.remove(q)
                elif os.path.isdir(q):
                    os.rmdir(q)
        expect("the digest of the restored chapter is the stamped one", chapter_digest(chapter_pages(site)) == dg)
    print("proved-pages selftest: " + ("FAIL" if bad else "PASS"))
    return 1 if bad else 0


def plant(root, rel, data):
    """The file rel under root with bytes data (its folders made)."""
    p = os.path.join(root, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(data)


def read_all(root):
    """{path: bytes} of the regular files under root (no link followed)."""
    out = {}
    for d, _, fs in os.walk(root):
        for f in fs:
            p = os.path.join(d, f)
            if not os.path.islink(p):
                out[os.path.relpath(p, root)] = open(p, "rb").read()
    return out


def main(argv):
    """Parse argv and run the command; returns the exit status."""
    try:
        return run(argv)
    except Refused as e:
        print(f"proved-pages: {e}")
        return 1
    except (OSError, ValueError, KeyError, UnicodeDecodeError) as e:
        print(f"proved-pages: {type(e).__name__}: {e}")
        return 1


def run(argv):
    """The commands (see the module docstring)."""
    if argv == ["selftest"]:
        return selftest()
    if len(argv) == 5 and argv[0] in ("install", "same") and argv[3] == "--origin":
        if argv[0] == "install":
            n = install(argv[1], argv[2], argv[4])
            print(f"proved-pages: {CHAPTER}/ written from the verdict ({n} pages; phase A's removed)")
            return 0
        probs = same(argv[1], argv[2], argv[4])
        for p in probs:
            print(f"proved-pages: {p}")
        if not probs:
            print(f"proved-pages: every page of {CHAPTER}/ is the verdict's, and no other file is there")
        return 1 if probs else 0
    if len(argv) == 3 and argv[0] == "anchors":
        probs = anchors(argv[1], argv[2])
        for p in probs:
            print(f"proved-pages: {p}")
        if not probs:
            print(f"proved-pages: every anchor is on the block Verso gives it ({len(anchors_of(load(argv[2])))} anchors)")
        return 1 if probs else 0
    if len(argv) == 2 and argv[0] == "digest":
        print(chapter_digest(chapter_pages(argv[1])))
        return 0
    if len(argv) == 3 and argv[0] == "record" and argv[2] in ("--present", "--absent"):
        probs = record(argv[1], argv[2] == "--present")
        for p in probs:
            print(f"proved-pages: {p}")
        if not probs:
            print("proved-pages: " + ("the release record names the digest of the chapter's pages"
                                      if argv[2] == "--present" else "no release record"))
        return 1 if probs else 0
    if len(argv) == 6 and argv[0] == "render" and argv[2] == "--origin" and argv[4] == "--into":
        files = pages_of(load(argv[1]), argv[3])
        parent, name = os.path.split(os.path.abspath(argv[5]))
        pfd = os.open(parent, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            write_tree(pfd, name, files)
        finally:
            os.close(pfd)
        print(f"proved-pages: {len(files)} pages written to {argv[5]}")
        return 0
    return usage()


def usage():
    """Print the usage lines; exit status 2."""
    print(__doc__.split("\n\n")[1], file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
