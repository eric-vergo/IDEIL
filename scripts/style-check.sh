#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Style gate for IDEiL's Lean files (docs/STYLE.md): header, module docstring, 100 columns, no
# ticket references in comments, no trailing whitespace / tabs / CRLF, one final newline.
#   bash scripts/style-check.sh                    report per rule and group; fails only on a
#                                                  violation under scripts/style-enforced.txt
#   bash scripts/style-check.sh --list [SEL...]    every violation as file:line:col: rule: message
#   bash scripts/style-check.sh --enforce [SEL...] the same, exit 1 on any violation
#   bash scripts/style-check.sh --fix-safe SEL...  the mechanical fixes only (never reflows code)
#   bash scripts/style-check.sh --explain RULE|all what a rule means, with before/after examples
#   bash scripts/style-check.sh --selftest         every rule on generated fixtures
#   SEL: a file, a directory ending in /, a glob, or --group NAME (scripts/style-check.py GROUPS); --doc adds the
#   undocumented declarations from `lake exe ideil-doc-check` (needs a build).
# Exit status: 0 on PASS, 1 on a violation where one is enforced (or a failed self-test), 2 on a
# bad argument.
# Shell, not Lean: the entry point qa.sh and the gates call; the checking is the Python next to
# it (scripts/style-check.py), which runs without building anything.
set -u
exec python3 -I "$(dirname "${BASH_SOURCE[0]}")/style-check.py" "$@"
