#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Compares the auto-blueprint's declarations and edges with the first research experiment's view of
the same modules (docs/research/round7/AUTO-BLUEPRINT.md §2), and sorts every difference by its cause.

    python3 -I docs/qa/round8/autobp/compare.py DUMP PREFIX

DUMP is the JSON array `ideil-engine --auto-blueprint DIR --compat --dump DUMP` writes; PREFIX selects
the modules the research read (`RokickiConstant`, `Noperthedron.`). The research's view (every constant
of a module that is not an internal detail, and its uses of such constants) is in each module's
`compat`; the product's are its `nodes` and their `uses`. Prints the counts of both, then each
declaration or edge found by one side only, grouped by cause.
Python, not Lean: an analysis of the dump from outside the app.
Exit status: 0 when every difference has a known cause, 1 otherwise, 2 on a usage error.
"""
import json
import sys
from collections import Counter

COMPANIONS = {"mk", "rec", "casesOn", "recOn", "noConfusion", "noConfusionType", "injEq", "inj",
              "sizeOf_spec", "ctorIdx", "congr_simp"}


def cause(name, nodes):
    """Why a constant of the research's view is not a declaration of the product (or the reverse)."""
    if name.startswith("_private"):
        return "private declaration (the research left private names out)"
    last = name.split(".")[-1]
    if last in COMPANIONS:
        return "companion Lean generates for an inductive type (folded into the type)"
    if name not in nodes:
        return "structure field or generated declaration without a source range of its own"
    return "unexplained"


def edge_cause(a, b, research, nodes, rdecls):
    """Why an edge is on one side only (`research`: it is in the research view only)."""
    if a.startswith("_private") or b.startswith("_private"):
        return "an end is a private declaration"
    if research and (a not in nodes or b not in nodes):
        return "an end is not a declaration of the product (companion or field: folded)"
    if not research and (a not in rdecls or b not in rdecls):
        return "an end is not in the research view"
    if a == b:
        return "self edge"
    if research:
        return "unexplained"
    return "through an auxiliary lemma or companion (the product walks helpers)"


def main(argv):
    """Load the dump, compare the two views over the modules with the prefix, print the causes."""
    if len(argv) != 3:
        print(__doc__)
        return 2
    entries = [e for e in json.load(open(argv[1])) if e["module"].startswith(argv[2])]
    rdecls, redges = set(), set()
    for e in entries:
        c = e["data"]["compat"]
        rdecls |= set(c["declarations"])
        redges |= set(map(tuple, c["edges"]))
    nodes = {n["name"] for e in entries for n in e["data"]["nodes"]}
    pedges = {(n["name"], u["name"]) for e in entries for n in e["data"]["nodes"] for u in n["uses"]}
    print(f"modules {len(entries)}")
    print(f"research view: {len(rdecls)} declarations, {len(redges)} edges")
    print(f"product:       {len(nodes)} declarations, {len(pedges)} edges")
    unexplained = 0
    for title, names in (("declarations in the product only", nodes - rdecls),
                         ("declarations in the research view only", rdecls - nodes)):
        counts = Counter(cause(n, nodes) for n in names)
        print(f"{title}: {len(names)}")
        for k, v in counts.most_common():
            print(f"  {v:4}  {k}")
        unexplained += counts["unexplained"]

    for title, es, research in (("edges in the product only", pedges - redges, False),
                                ("edges in the research view only", redges - pedges, True)):
        counts = Counter(edge_cause(a, b, research, nodes, rdecls) for a, b in es)
        print(f"{title}: {len(es)}")
        for k, v in counts.most_common():
            print(f"  {v:4}  {k}")
        unexplained += counts["unexplained"]
    return 1 if unexplained else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
