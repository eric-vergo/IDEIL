#!/usr/bin/env bash
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
# Style gate for IDEiL's Lean files (docs/STYLE.md): header, module docstring, 100 columns, no
# ticket references in comments, no trailing whitespace / tabs / CRLF, one final newline.
#   bash scripts/style-check.sh                    report per rule and package; fails only on a
#                                                  violation under scripts/style-enforced.txt
#   bash scripts/style-check.sh --list [SEL...]    every violation as file:line:col: rule: message
#   bash scripts/style-check.sh --enforce [SEL...] the same, exit 1 on any violation
#   bash scripts/style-check.sh --fix-safe SEL...  the mechanical fixes only (never reflows code)
#   bash scripts/style-check.sh --explain RULE|all what a rule means, with before/after examples
#   bash scripts/style-check.sh --selftest         every rule on generated fixtures
#   SEL: a file, a directory ending in /, a glob, or --package C2a..C2f|manual; --doc adds the
#   undocumented declarations from `lake exe ideil-doc-check` (needs a build).
# Exit status: 0 on PASS, 1 on a violation where one is enforced (or a failed self-test), 2 on a
# bad argument.
# Shell, not Lean: the entry point qa.sh and the agents call; the checking is the Python next to
# it (scripts/style-check.py), which runs without building anything.
set -u
exec python3 -I "$(dirname "${BASH_SOURCE[0]}")/style-check.py" "$@"
