# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
"""Corrupts an NDJSON export of a Lean environment: gives theorem NAME the type `False`.

    python3 corrupt.py IN.ndjson OUT.ndjson [NAME]

Appends the name `False` and the expression `.const False []` when the export does not have them
yet, then points the theorem's `type` at that expression. The value is left alone, so a sound
checker must reject (or at least not accept) the result. Run by tests/kernel/run.sh; test tooling,
never shipped. Python because it is JSON line rewriting with the standard library, with no build
needed.
"""

import json
import sys


def main(src, dst, thm="t"):
    """Write to `dst` a copy of the export `src` in which theorem `thm` (default `t`) has the type
    `False`; exits with a message when the theorem or its record is missing.
    """
    lines = [json.loads(l) for l in open(src) if l.strip()]
    names = {}  # index -> full dotted name
    max_name = max_expr = 0
    for o in lines:
        if "in" in o:
            i = o["in"]
            max_name = max(max_name, i)
            if "str" in o:
                s = o["str"]
                pre = names.get(s["pre"], "")
                names[i] = (pre + "." if pre else "") + s["str"]
        if "ie" in o:
            max_expr = max(max_expr, o["ie"])
    by_name = {v: k for k, v in names.items()}
    extra = []
    false_name = by_name.get("False")
    if false_name is None:
        false_name = max_name + 1
        extra.append({"in": false_name, "str": {"pre": 0, "str": "False"}})
    false_expr = max_expr + 1
    extra.append({"ie": false_expr, "const": {"name": false_name, "us": []}})
    target = by_name.get(thm)
    if target is None:
        sys.exit("theorem %s not in export" % thm)
    out, done = [], False
    for o in lines:
        if "thm" in o and o["thm"]["name"] == target and not done:
            out.extend(extra)
            o["thm"]["type"] = false_expr
            done = True
        out.append(o)
    if not done:
        sys.exit("no thm record for %s" % thm)
    with open(dst, "w") as f:
        for o in out:
            f.write(json.dumps(o, separators=(",", ":"), ensure_ascii=False) + "\n")


if __name__ == "__main__":
    main(*sys.argv[1:])
