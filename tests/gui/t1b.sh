#!/usr/bin/env bash
# WP5-T1b: scripted GUI flows that assert on behaviour (docs/decisions/WP5-T1b-harness.md): every check is an
# `expect` step in the script (the app exits 3 with the step and the value it saw when one fails), so this
# runner only prepares the files, runs scripts/gui-drive.sh and reports. Hold the GUI lock (gui-smoke does).
# Usage: bash tests/gui/t1b.sh [out-dir] [flow…]   flows: web noper fresh infoview chrome search outline xfail (default: all)
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "t1b: SKIP (not macOS)"; exit 0; }
out="${1:-/tmp/ideil-t1b}"; shift 2>/dev/null
flows="${*:-web noper fresh infoview chrome search outline xfail}"
fail=0; summary=""
# run <name> <work dir> <env> <args…>: tests/gui/<name>.txt in gui-drive; PASS = exit 0
run() {
  local name="$1" work="$2" env="$3"; shift 3
  local t0 r code n; t0=$(date +%s)
  r="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$work" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-150}" GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_WEB_TRACE=1 $env" bash scripts/gui-drive.sh "tests/gui/$name.txt" "$@")"; code=$?
  n="$(grep -c '^expect ok' "$work/gui.log" 2>/dev/null)"
  if [ "$code" -ne 0 ]; then
    echo "$r" | grep -v evalr | tail -12; grep -E 'expect failed|^uncaught' "$work/gui.log" | tail -3
    echo "t1b: FAIL ($name: exit $code after $n expects; log $work/gui.log)"; fail=1; return 1
  fi
  summary="$summary $name:$n/$(( $(date +%s) - t0 ))s"; return 0
}
# the fake blueprint project with the B8 fixture site as its built site (and the site's B8/Alpha.lean)
bpproj() {
  local w; w="$(mktemp -d /tmp/ideil-t1b.XXXXXX)"; bash tests/fixtures/blueprint/mkproj.sh "$w" >/dev/null; rm -f "$w/proj/.slow"
  mkdir -p "$w/proj/_out/site" "$w/proj/B8"; cp -R tests/fixtures/web-site "$w/proj/_out/site/html-multi"
  cp tests/fixtures/web-site/B8/Alpha.lean "$w/proj/B8/Alpha.lean"; echo "$w"
}
bpenv() { echo "IDEIL_ENGINE=embedded ELAN_HOME=$1/elan IDEIL_OPEN_URL=$1/open.sh IDEIL_B1_TAG=ideil-b1-$(basename "$1")"; }
for f in $flows; do
  case "$f" in
    web)  # open, navigation, lean:decl, Reveal, history, find bar, detach / dock / close
      w="$(bpproj)"; run t1b_web_flow "$w/proj" "$(bpenv "$w")" tests/fixtures/blueprint/A.lean && rm -rf "$w"
      pkill -f "ideil-b1-$(basename "$w")" 2>/dev/null ;;
    noper)  # the real Noperthedron site when built: theme switch persistence, lean:decl, Reveal, Ready to Prove, graph
      if [ -f /tmp/noper5/_out/site/html-multi/index.html ] && [ -f /tmp/noper5/lakefile.lean ]; then
        w="$(mktemp -d /tmp/ideil-t1b-noper.XXXXXX)"; rsync -a --exclude .lake --exclude .git /tmp/noper5/ "$w/noper/"
        bash tests/fixtures/blueprint/mkproj.sh "$w/fake" >/dev/null  # a fake toolchain: a stale check rebuilds with the fake lake
        run t1b_web_noper "$w/work" "IDEIL_ENGINE=off ELAN_HOME=$w/fake/elan" "$w/noper" && rm -rf "$w"
      else echo "t1b: noper SKIP (no built site at /tmp/noper5/_out/site)"; fi ;;
    fresh)  # stale → banner → rebuild → reload of the changed page only, fresh → no build, force, rebuild on save, failure
      w="$(bpproj)"; sleep 1
      printf 'import A\ndef chapter := 9\n' > "$w/proj/blueprint/Chapter.lean"; echo 5 > "$w/proj/.sleep"
      echo Chapter-One/index.html > "$w/proj/.change"; echo index.html > "$w/proj/.change2"
      run t1b_fresh_flow "$w/proj" "$(bpenv "$w") IDEIL_FAKE_LAKE_LOG=$w/lake.log IDEIL_BLUEPRINT_TRACE=$w/trace.txt T1B_LOG=$w/proj/gui.log" tests/fixtures/blueprint/A.lean && rm -rf "$w"
      pkill -f "ideil-b1-$(basename "$w")" 2>/dev/null ;;
    infoview)  # the PLAN-3 infoview checklist (embedded engine, ok.lean)
      w="$(mktemp -d /tmp/ideil-t1b-info.XXXXXX)"; run t1b_infoview "$w" "IDEIL_ENGINE=embedded" tests/fixtures/ok.lean && rm -rf "$w" ;;
    chrome)  # every chrome target by name with its effect
      w="$(mktemp -d /tmp/ideil-t1b-chrome.XXXXXX)"
      run t1b_chrome "$w" "IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" tests/fixtures/split/a.lean tests/fixtures/split/b.lean tests/fixtures/split/c.lean tests/fixtures/type_error.lean && rm -rf "$w" ;;
    search)  # Find in Files, a press on a result row, Replace in Files
      w="$(mktemp -d /tmp/ideil-t1b-search.XXXXXX)"
      run t1b_search "$w" "IDEIL_ENGINE=off" tests/fixtures/split/a.lean tests/fixtures/split/b.lean && rm -rf "$w" ;;
    outline)  # the OUTLINE under the embedded and the supervised engine
      for eng in embedded supervised; do
        w="$(mktemp -d /tmp/ideil-t1b-outline.XXXXXX)"
        run t1b_outline "$w" "IDEIL_ENGINE=$eng IDEIL_INFOVIEW_AUTO=off" tests/fixtures/nav.lean && rm -rf "$w"
      done ;;
    xfail)  # expected failures (docs/qa/BUGS.md T5-*): PASS while the bug is there
      w="$(mktemp -d /tmp/ideil-t1b-xfail.XXXXXX)"
      GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$w" GUI_DRIVE_TIMEOUT=90 GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=embedded IDEIL_INFOVIEW_AUTO=off" \
        bash scripts/gui-drive.sh tests/gui/t1b_xfail_t5_02.txt tests/fixtures/split/a.lean tests/fixtures/type_error.lean >/dev/null; c=$?
      if [ "$c" = 3 ] && grep -q "expect failed (step 8" "$w/gui.log"; then summary="$summary t1b_xfail_t5_02:xfail"; rm -rf "$w"
      elif [ "$c" = 0 ]; then echo "t1b: FAIL (t1b_xfail_t5_02 passed: T5-02 is fixed, move its steps into t1b_chrome)"; fail=1
      else grep "expect failed" "$w/gui.log"; echo "t1b: FAIL (t1b_xfail_t5_02: exit $c before the expected failure)"; fail=1; fi ;;
    *) echo "t1b: unknown flow $f"; fail=1 ;;
  esac
done
[ "$fail" = 0 ] && echo "t1b: PASS (flow:expects/seconds$summary)" || echo "t1b: FAIL"
exit "$fail"
