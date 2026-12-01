#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Every file a module of Ideil/ or IdeilGui/ embeds with `include_str` is a tracked input of that
# module's build, so a change of the file rebuilds the module (Lake itself does not see an embedded
# file). For each `include_str "<path>"` the file must be either a Lean module the embedding module
# imports, or an input recorded in the module's build trace (.lake/build/lib/lean/<Module>.trace),
# which is where the lakefile's `input_file` targets named in a library's `needs` end up
# (`generatorManifest` for Ideil/Project/Scaffold.lean). Reads only; needs the library built.
#   bash tests/build/manifest_dep.sh
# Exit status: 0 when every embedded file is tracked, 1 when one is not (it is named), 2 when a
# module's trace is missing (build first).
# Shell, not Lean: it reads Lake's own trace files and the sources as text, after the build.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
fail=0; seen=0
while IFS=: read -r src _ rest; do
  rel="$(printf '%s' "$rest" | sed -n 's/.*include_str "\([^"]*\)".*/\1/p')"
  [ -n "$rel" ] || continue
  seen=$((seen+1))
  # the embedded file, as a path from the repository root (the term resolves it beside the source)
  file="$(cd "$(dirname "$src")" && cd "$(dirname "$rel")" 2>/dev/null && pwd -P)/$(basename "$rel")"
  file="${file#"$(pwd -P)"/}"
  [ -f "$file" ] || { echo "manifest_dep: FAIL $src embeds $rel, which does not exist"; fail=1; continue; }
  case "$file" in
    *.lean) mod="$(printf '%s' "${file%.lean}" | tr / .)"
            if grep -qE "^(public )?import $mod\$" "$src"; then echo "manifest_dep: $src embeds $file (imported)"; continue; fi ;;
  esac
  trace=".lake/build/lib/lean/${src%.lean}.trace"
  [ -f "$trace" ] || { echo "manifest_dep: no $trace (build the library first)"; exit 2; }
  # the trace is JSON printed over several lines: an input is its path, a comma, then its hash
  if tr -d '\n' < "$trace" | grep -qE "\"[^\"]*/$file\", *\"[0-9a-f]{16}\""; then
    echo "manifest_dep: $src embeds $file (a build input)"
  else
    echo "manifest_dep: FAIL $src embeds $file, which is not an input of its build (lakefile.lean: input_file and needs)"
    fail=1
  fi
done < <(grep -rn 'include_str "' Ideil IdeilGui --include='*.lean' | grep -v '^[^:]*:[0-9]*: *--')
[ "$seen" -gt 0 ] || { echo "manifest_dep: FAIL no include_str found (the scan is broken)"; exit 1; }
[ "$fail" = 0 ] && echo "manifest_dep: PASS" || echo "manifest_dep: FAIL"
exit "$fail"
