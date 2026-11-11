#!/usr/bin/env bash
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
# A fake Lake project with a blueprint and a fake elan toolchain for the blueprint tests.
# Usage: bash tests/fixtures/blueprint/mkproj.sh <dir>
#   <dir>/proj: lakefile.toml, lean-toolchain (v4.35.0), BlueprintMain.lean, blueprint/, A.lean, `.slow`
#               (the first `vbp build` sleeps until cancelled; see fake-lake.sh)
#   <dir>/elan/toolchains/leanprover--lean4---v4.35.0/bin/{lean,lake}: `lake` is fake-lake.sh
#   <dir>/open.sh: an `IDEIL_OPEN_URL` opener appending its argument to <dir>/opened.txt
# Run the app with ELAN_HOME=<dir>/elan IDEIL_OPEN_URL=<dir>/open.sh (IDEIL_B1_TAG tags the fake server).
# IDEIL_MKPROJ_RESIDENT=1 gives the project a VersoBlueprint whose `vbp` has `--resident` and no
# `.slow`.
# Output: the project directory, <dir>/proj, on stdout. Exit status: 0, or the failing command's
# (set -e).
# Shell, not Lean: it writes a directory tree of files and executable scripts for other tests to
# point the app at.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
dir="${1:?usage: mkproj.sh <dir>}"
mkdir -p "$dir/proj/blueprint" "$dir/elan/toolchains/leanprover--lean4---v4.35.0/bin"
printf 'name = "bpproj"\ndefaultTargets = ["Bpproj"]\n\n[[lean_lib]]\nname = "Bpproj"\nroots = ["A"]\n\n[[lean_lib]]\nname = "Book"\nsrcDir = "blueprint"\n' > "$dir/proj/lakefile.toml"
printf 'leanprover/lean4:v4.35.0\n' > "$dir/proj/lean-toolchain"
# round 5 B9: the generator's import closure (`Book` → `Chapter` → `A`) is what the freshness fingerprint hashes
printf 'import Book\n-- blueprintMain (%%doc Book)\ndef main : IO Unit := pure ()\n' > "$dir/proj/BlueprintMain.lean"
printf 'import Chapter\n#doc (Manual) "Book" =>\n' > "$dir/proj/blueprint/Book.lean"
printf 'import A\ndef chapter := 1\n' > "$dir/proj/blueprint/Chapter.lean"
cp "$here/A.lean" "$dir/proj/A.lean"
: > "$dir/proj/.slow"
cp "$here/fake-lake.sh" "$dir/elan/toolchains/leanprover--lean4---v4.35.0/bin/lake"
printf '#!/bin/sh\nexit 1\n' > "$dir/elan/toolchains/leanprover--lean4---v4.35.0/bin/lean"
printf '#!/bin/sh\necho "$1" >> "%s/opened.txt"\n' "$dir" > "$dir/open.sh"
chmod +x "$dir/elan/toolchains/leanprover--lean4---v4.35.0/bin/lake" "$dir/elan/toolchains/leanprover--lean4---v4.35.0/bin/lean" "$dir/open.sh"
# round 6 S5: IDEIL_MKPROJ_RESIDENT=1 gives the project a VersoBlueprint whose `vbp` has `--resident`
# (the fake lake then runs a resident session) and no `.slow` first build
if [ -n "${IDEIL_MKPROJ_RESIDENT:-}" ]; then
  mkdir -p "$dir/proj/.lake/packages/VersoBlueprint/src/VersoBlueprint"
  printf '| "--reproducible", args => ...\n| "--resident", args => ...\n' > "$dir/proj/.lake/packages/VersoBlueprint/src/VersoBlueprint/VbpMain.lean"
  rm -f "$dir/proj/.slow"
fi
echo "$dir/proj"
