#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The release check's entry point: runs scripts/release_check.py with the same arguments (what a
# published tree must not contain and what it must; the rules are listed in that file).
#   bash scripts/release-check.sh <tree> [--allow FILE]   check a tree exported by release-tree.sh
#   bash scripts/release-check.sh --selftest              the planted faults
# Exit status: the checker's (0 pass, 1 findings, 2 usage).
# Shell, not Lean: a one-line entry point for a check that must run on an exported tree without a build.
exec python3 -I "$(dirname "$0")/release_check.py" "$@"
