# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Fill in tests/gui/web_nodeview.txt for one built blueprint site (tests/gui/app-flows.sh flow `nodeview`).

    python3 -I tests/gui/nodeview_flow.py <site html-multi dir> <template> <out script> [name]

Reads the site's -verso-data/blueprint-node-views.json (written by the verso-blueprint fork's
dependency graph) and picks a node whose view has both columns and, when there is one, a node
whose view is Lean only, each with the file of its first declaration (`data-lean-source`) and the
last part of its name (the line a jump lands on shows it).
The Lean-only node is taken from another file than the first, so each jump shows. Without a
Lean-only node the template's `#LEAN` lines are dropped; `#AXIOMS` lines stay only when the
chosen node's view has an Axioms row (a site built before the fork listed axioms has none);
`#PICK` lines stay only when the chosen node has several declarations (a node with one is preferred, and one whose name only one
file of the project declares). `#SBS` lines stay when a chapter page has a side-by-side node with
both a prose proof and a Lean proof (@SBSPAGE@ its page, @SBSNODE@ its label as a JavaScript
string). Prints "both <label>", "lean <label>" or "lean none", and "sbs <label>" or "sbs none";
exit 2 when the site has no node views or no node with both columns. With a
name, the shots are `nodeview_<name>_…png`, so two sites' shots do not overwrite each other.
"""
import html as htmllib
import json
import os
import re
import sys
import urllib.parse


def first_source(html):
    """(file name, last part of the declaration's name) of a view's first declaration with a
    `data-lean-source="<path>:<line>:<col>-…"`, or None."""
    m = re.search(r'data-lean-decl="([^"]+)" data-lean-source="([^":]+):\d+:', html)
    return (m.group(2).rsplit("/", 1)[-1], m.group(1).rsplit(".", 1)[-1]) if m else None


def decl_count(html):
    """The number of declarations a view names (`data-lean-decls`, space separated)."""
    m = re.search(r'data-lean-decls="([^"]*)"', html)
    return len(m.group(1).split()) if m else 0


def declaring_files(root, name):
    """How many `.lean` files under `root` (outside `.lake` and `_out`) declare `name`."""
    pat = re.compile(r"\b(theorem|lemma|def|abbrev|structure|class|inductive|instance)\s+(\S*\.)?"
                     + re.escape(name) + r"\b")
    n = 0
    for d, dirs, files in os.walk(root):
        dirs[:] = [x for x in dirs if x not in (".lake", "_out", ".git")]
        for f in files:
            if f.endswith(".lean"):
                with open(os.path.join(d, f), encoding="utf-8", errors="replace") as h:
                    if pat.search(h.read()):
                        n += 1
    return n


def layout(html):
    """A view's `data-bp-node-view-layout` (both, lean or informal)."""
    m = re.search(r'data-bp-node-view-layout="(\w+)"', html)
    return m.group(1) if m else ""


def linked_proof_node(site):
    """(page folder, label) of the first side-by-side node, in a run, with both a prose proof and a
    Lean proof (the node whose "Proof [show]" opens both), or None."""
    for d in sorted(os.listdir(site)):
        page = os.path.join(site, d, "index.html")
        if d.startswith("-") or not os.path.isfile(page):
            continue
        with open(page, encoding="utf-8") as f:
            text = f.read()
        if 'class="bp_sbs_run"' not in text:
            continue
        # each node up to the next node or run: its informal column, then its Lean column
        starts = re.compile(r'<div class="bp_sbs(?: bp_sbs_single)?" data-bp-node="|<div class="bp_sbs_run">')
        for chunk in starts.split(text)[1:]:
            label, _, rest = chunk.partition('"')
            informal, _, formal = rest.partition('class="bp_sbs_formal"')
            if 'data-bp-facet="proof"' in informal and "bp_decl_source_proof" in formal:
                return d + "/", htmllib.unescape(label)
    return None


def main(site, template, out, name=""):
    """Pick the nodes, fill the template, write the script."""
    try:
        with open(site + "/-verso-data/blueprint-node-views.json", encoding="utf-8") as f:
            entries = json.load(f).get("entries", [])
    except OSError:
        print("no node views")
        return 2
    views = [(e["label"], e["html"], first_source(e["html"])) for e in entries]
    lean = next(((l, s) for l, h, s in views if layout(h) == "lean" and s and "bp_lean_jump" in h), None)
    candidates = [(decl_count(h), l, s) for l, h, s in views if layout(h) == "both" and s
                  and "bp_lean_jump" in h and (lean is None or s[0] != lean[1][0])]
    # a node with one declaration first (the toolbar's Lean then jumps without a pick), whose name only
    # one file of the project declares (a jump by name cannot land on another file's declaration)
    root = os.path.normpath(os.path.join(site, "..", "..", ".."))
    candidates.sort(key=lambda c: (c[0] != 1, declaring_files(root, c[2][1]) != 1))
    both = (candidates[0][1], candidates[0][2]) if candidates else None
    several = bool(candidates) and candidates[0][0] > 1
    axioms = both is not None and any(
        l == both[0] and "bp_node_view_axioms" in h for l, h, _ in views)
    if both is None:
        print("no node with both columns")
        return 2
    subst = {
        "@BOTH@": both[0], "@BOTHFILE@": both[1][0], "@BOTHNAME@": both[1][1],
        "@BOTHFRAG@": "node=" + urllib.parse.quote(both[0], safe="-_.!~*'()"),
    }
    if lean:
        subst.update({"@LEAN@": lean[0], "@LEANFILE@": lean[1][0], "@LEANNAME@": lean[1][1]})
    sbs = linked_proof_node(site)
    if sbs:
        subst.update({"@SBSPAGE@": sbs[0], "@SBSNODE@": json.dumps(sbs[1])})
    with open(template, encoding="utf-8") as f:
        lines = f.read().splitlines()
    kept = []
    for line in lines:
        if line.startswith("#LEAN"):
            if not lean:
                continue
            line = line[len("#LEAN "):]
        if line.startswith("#AXIOMS"):
            if not axioms:
                continue
            line = line[len("#AXIOMS "):]
        if line.startswith("#SBS"):
            if not sbs:
                continue
            line = line[len("#SBS "):]
        if line.startswith("#PICK"):
            if not several:
                continue
            line = line[len("#PICK "):]
        for k, v in subst.items():
            line = line.replace(k, v)
        if name and line.startswith("shot nodeview_"):
            line = line.replace("shot nodeview_", "shot nodeview_" + name + "_", 1)
        kept.append(line)
    with open(out, "w", encoding="utf-8") as f:
        f.write("\n".join(kept) + "\n")
    print("both " + both[0])
    print("lean " + (lean[0] if lean else "none"))
    print("axioms " + ("yes" if axioms else "none"))
    print("sbs " + (sbs[1] if sbs else "none"))
    return 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:5]))
