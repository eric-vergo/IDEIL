#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
# Check the About panel and manual credits with visible and missing names.
# Shell, not Lean: this test runs the command that the build scripts use.
set -eu
cd "$(dirname "$0")/../.."
d="$(mktemp -d)"
trap 'rm -rf "$d"' EXIT
check=(python3 -I scripts/notice-check.py)
"${check[@]}" credits mac/Credits.html
# Leave the repository URL in place when the panel loses its text.
sed 's|>LeAnTeX<|>math<|g; s| LeAnTeX | math |g' mac/Credits.html >"$d/page"
if "${check[@]}" credits "$d/page" 2>/dev/null; then
  echo "FAIL: accepted only a URL in Credits.html"; exit 1
fi
link='<a href="licenses/IDEiL-Apache-2.0.txt">Apache</a>'
for kind in manual credits; do
  printf '<li>%s for <b>LeAn</b>TeX.</li>\n' "$link" >"$d/page"
  "${check[@]}" "$kind" "$d/page"
  for text in '<!-- LeAnTeX -->' '<script>LeAnTeX</script>' '<style>LeAnTeX</style>' \
      '<a href="https://example.org/LeAnTeX">math</a>' 'https://example.org/LeAnTeX' \
      '<span hidden>LeAnTeX</span>'; do
    printf '<li>%s for %s.</li>\n' "$link" "$text" >"$d/page"
    if out="$("${check[@]}" "$kind" "$d/page" 2>&1)" || [[ "$out" != *"omits LeAnTeX"* ]]; then
      echo "FAIL: $kind, expected missing credit for $text, got $out"; exit 1
    fi
  done
done
printf '<li>%s</li><li>LeAnTeX</li>\n' "$link" >"$d/page"
if "${check[@]}" manual "$d/page" 2>/dev/null; then
  echo "FAIL: accepted a credit apart from its license"; exit 1
fi
echo "notice-check selftest: PASS"
