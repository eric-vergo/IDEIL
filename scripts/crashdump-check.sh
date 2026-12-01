#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Crash-dump guard: fails when a test run left new crash dumps in a Crashpad folder (VS Code's, by
# default), and names them.
#   scripts/crashdump-check.sh snapshot FILE    record the dumps present now
#   scripts/crashdump-check.sh compare FILE     list dumps added since FILE; exit 1 if any is ours
#   scripts/crashdump-check.sh run CMD ARGS...  snapshot, run CMD, compare (exit: CMD's, else 1 on dumps)
#   scripts/crashdump-check.sh status           the folders, their dump count and size
#   scripts/crashdump-check.sh selftest         check the guard on a fake folder, and crashpad-off.sh
# It only reads the folders; it never deletes or moves anything in them.
# Folders: IDEIL_CRASHPAD_DIRS (':'-separated), default every ~/Library/Application Support/*/Crashpad.
# A new dump counts as ours when its strings name this checkout (PWD, executable); others (another
# checkout of the project, VS Code itself) are listed as `foreign` and do not fail. IDEIL_CRASHDUMP_STRICT=1
# counts every new dump. Offenders print as `<size> <executable> <dump>`.
# Other environment: IDEIL_CRASHDUMP_SETTLE (seconds `compare` waits first, default 5, so a handler
# still writing its file is seen); IDEIL_CRASHDUMP_ROOT is exported by `run` for the dumps' strings.
# Exit status: 0 when no dump of ours is new (selftest: when every case passes), 1 otherwise, 2 on a
# wrong argument count or an unknown verb (the usage is printed).
# Shell, not Lean: it wraps arbitrary test commands and inspects the OS's crash folders with find,
# stat, strings and awk, with no IDEiL built.
set -u
export LC_ALL=C   # dumps are binary: byte-wise strings/grep/awk
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
settle="${IDEIL_CRASHDUMP_SETTLE:-5}"   # seconds for a handler still writing to create its file

# dirs: print the Crashpad folders to watch, one per line: IDEIL_CRASHPAD_DIRS split on ':', else
# every ~/Library/Application Support/*/Crashpad that exists (the real home: IDEIL_REAL_HOME under
# scripts/home-isolate.sh's scratch HOME).
dirs() {
  if [ -n "${IDEIL_CRASHPAD_DIRS:-}" ]; then tr ':' '\n' <<<"$IDEIL_CRASHPAD_DIRS"
  else for d in "${IDEIL_REAL_HOME:-$HOME}/Library/Application Support"/*/Crashpad; do [ -d "$d" ] && echo "$d"; done; fi
}

# One line per dump: <path>\t<bytes>
list() {
  dirs | while IFS= read -r d; do
    [ -d "$d" ] && find "$d" -type f \( -name '*.dmp' -o -name '*.dmp.*' \) -exec stat -f '%N	%z' {} + 2>/dev/null
  done | sort
}

# The dump's executable and whether it is ours, from the first 64 MiB of its strings: ours when a
# string is this checkout's path (`PWD=<root>`, `<root>/.lake/build/bin/...`, the env marker
# `IDEIL_CRASHDUMP_ROOT=<root>` that `run` and qa.sh export) or STRICT is set. A dump is keyed by
# its file name, so one Crashpad moves from new/ to pending/ or completed/ is not new.
inspect() {  # inspect <dump> -> "<exe>\t<ours|foreign>"
  local s exe who=foreign
  s="$(head -c 67108864 "$1" 2>/dev/null | strings -n 6)"
  exe="$(grep -m1 -E '^executable_path=' <<<"$s" | sed 's/^executable_path=//')"
  [ -z "$exe" ] && exe="$(grep -m1 -E '^/[^ ]*/(bin|MacOS)/[^/ ]+$' <<<"$s")"
  if [ "${IDEIL_CRASHDUMP_STRICT:-0}" = 1 ] || awk -v r="$root" '
       { sub(/^(PWD|executable_path|IDEIL_CRASHDUMP_ROOT)=/, "") }
       $0 == r || index($0, r "/") == 1 { found = 1; exit }
       END { exit !found }' <<<"$s"; then who=ours; fi
  printf '%s\t%s\n' "${exe:-?}" "$who"
}

# compare <snapshot>: wait $settle seconds, then list the dumps present now that are not in the
# snapshot file (matched by file name), one per line as `NEW|foreign <size in MiB> <executable>
# <path>`, and print a summary line. Returns 1 when any new dump is ours, 2 when the snapshot file
# is missing, else 0.
compare() {  # compare <snapshot>
  local snap=$1 ours=0 foreign=0 bytes=0 tag exe who
  [ -f "$snap" ] || { echo "crashdump-check: no snapshot $snap" >&2; return 2; }
  sleep "$settle"
  while IFS=$'\t' read -r path size; do
    [ -n "$path" ] || continue
    IFS=$'\t' read -r exe who < <(inspect "$path")
    if [ "$who" = ours ]; then ours=$((ours+1)); bytes=$((bytes+size)); tag=NEW
    else foreign=$((foreign+1)); tag=foreign; fi
    printf '  %s %6s MiB  %s  %s\n' "$tag" $((size/1048576)) "$exe" "$path"
  done < <(list | awk -F'\t' '{ n = split($1, p, "/"); id = p[n] }
                     FILENAME == ARGV[1] { seen[id] = 1; next } !(id in seen)' "$snap" -)
  if [ $ours -gt 0 ]; then
    echo "crashdump-check: FAIL: $ours new crash dump(s) from this checkout, $((bytes/1048576)) MiB ($foreign from elsewhere)"
    echo "  (a test child crashed under an inherited crash handler: is scripts/crashpad-off.sh sourced?)"
    return 1
  fi
  echo "crashdump-check: OK: 0 new crash dumps from this checkout ($foreign from elsewhere; $(wc -l <"$snap" | tr -d ' ') before)"
}

# Self-test on a fake Crashpad folder (never the real ones) and of the crashpad-off re-exec.
selftest() {
  local t ok=0 bad=0 out
  t="$(mktemp -d /tmp/ideil-crashdump-selftest.XXXXXX)"; mkdir -p "$t/cp/new" "$t/cp/pending" "$t/cp/completed"
  # st <got> <want> <label>: selftest assertion; counts a pass in `ok`, or a failure in `bad` and
  # prints `selftest FAIL: <label>`.
  st() { if [ "$1" = "$2" ]; then ok=$((ok+1)); else bad=$((bad+1)); echo "selftest FAIL: $3 (got $1, want $2)"; fi; }
  ( export IDEIL_CRASHPAD_DIRS="$t/cp" IDEIL_CRASHDUMP_SETTLE=0
    "$0" snapshot "$t/s0" >/dev/null
    printf 'MDMP\0\0executable_path=%s/.lake/build/bin/ideil\0PWD=%s\0' "$root" "$root" >"$t/cp/new/a.dmp"
    "$0" compare "$t/s0" >"$t/o1"; echo $? >"$t/r1"
    "$0" snapshot "$t/s1" >/dev/null; mv "$t/cp/new/a.dmp" "$t/cp/completed/a.dmp"
    printf 'MDMP\0\0/elsewhere/bin/lean\0PWD=/elsewhere/other-checkout\0' >"$t/cp/pending/b.dmp"
    "$0" compare "$t/s1" >"$t/o2"; echo $? >"$t/r2"
    IDEIL_CRASHDUMP_STRICT=1 "$0" compare "$t/s1" >/dev/null; echo $? >"$t/r3" )
  st "$(cat "$t/r1")" 1 "a dump naming this checkout fails"
  grep -q "NEW .*$root/.lake/build/bin/ideil" "$t/o1"; st $? 0 "the offender's executable is printed"
  st "$(cat "$t/r2")" 0 "a moved dump and a foreign dump pass"
  grep -q 'foreign .*/elsewhere/bin/lean' "$t/o2"; st $? 0 "the foreign dump is listed"
  st "$(cat "$t/r3")" 1 "STRICT counts the foreign dump"
  if [ "$(uname -s)" = Darwin ]; then
    printf '#!/usr/bin/env bash\nsource "%s/scripts/crashpad-off.sh"\necho "args=$*"\npython3 -I "%s/scripts/crashpad_off.py" --status\n' \
      "$root" "$root" >"$t/probe.sh"
    out="$(env -u IDEIL_CRASHPAD_OFF bash "$t/probe.sh" "a b" c 2>&1)"
    st "$(tr '\n' ';' <<<"$out")" "args=a b c;crashpad-handler: none;" "crashpad-off.sh re-execs with the args and no handler"
  fi
  rm -rf "$t"
  echo "crashdump-check selftest: $ok passed, $bad failed"; [ $bad -eq 0 ]
}

case "${1:-}" in
  selftest) selftest ;;
  snapshot) [ $# -eq 2 ] || exit 2; list >"$2"; echo "crashdump-check: $(wc -l <"$2" | tr -d ' ') dumps recorded" ;;
  compare) [ $# -eq 2 ] || exit 2; compare "$2" ;;
  run)
    shift; [ $# -ge 1 ] || exit 2
    snap="$(mktemp /tmp/ideil-crashdump.XXXXXX)"; list >"$snap"
    IDEIL_CRASHDUMP_ROOT="$root" "$@"; rc=$?
    compare "$snap"; grc=$?; rm -f "$snap"
    [ $rc -ne 0 ] && exit $rc; exit $grc ;;
  status)
    dirs | while IFS= read -r d; do
      n=$(find "$d" -type f -name '*.dmp' 2>/dev/null | wc -l | tr -d ' ')
      echo "$d: $n dumps, $(du -sh "$d" 2>/dev/null | cut -f1)"
    done ;;
  *) sed -n '4,21p' "$0"; exit 2 ;;
esac
