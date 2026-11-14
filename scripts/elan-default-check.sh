#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The proof that the suites do not depend on `elan default` (docs/decisions/WP7-TR5-suite-toolchain.md):
# it builds a scratch ELAN_HOME whose settings name ANOTHER toolchain as the default (the one
# tests/fixtures/beam436 names, 4.36.0-rc2) and whose toolchains and proxies are symbolic links to the
# installed ones, in folders made read-only, then runs the suites under it with every PATH entry of the
# real ELAN_HOME removed. The real elan is only read: its `elan default` is never run, and nothing under
# it may change (the run fails, naming the paths, if anything under its toolchains/ or bin/ or its
# settings.toml is newer than the start). The suites run with the network denied through the proxy
# variables (a download elan would start fails at once), the loopback names excepted (the suites' own servers).
#   scripts/elan-default-check.sh [--probe] [qa] [engine] [pty]
#     (no suite named: qa and engine; qa is `qa.sh --quick`, which runs the pty suite too)
#     --probe   only the two probes: the scratch default answers with the other toolchain from a folder
#               without lean-toolchain, and the suites' set-up (scripts/env.sh) still gives the checkout's
# ELAN_DEFAULT_OUT: where the suites' logs go (default /tmp/ideil-elan-default-out.<checkout name>).
# Prints one line `elan-default: PASS|FAIL|SKIP (...)`. Exit status: 0 on PASS or SKIP (the other
# toolchain not installed: the reason is printed), 1 on a failure, 2 on a usage error.
# Shell, not Lean: it sets up a scratch elan folder and runs the shell suite runners under it.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # no crash dumps from the suites' children
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root" || exit 2
probe=0; suites=()
for a in "$@"; do
  case "$a" in
    --probe) probe=1 ;;
    qa|engine|pty) suites+=("$a") ;;
    *) echo "usage: elan-default-check.sh [--probe] [qa] [engine] [pty]" >&2; exit 2 ;;
  esac
done
[ ${#suites[@]} -gt 0 ] || suites=(qa engine)
[ "$(uname -s)" = Darwin ] || { echo "elan-default: SKIP (elan's folder layout is checked on macOS)"; exit 0; }
real="${ELAN_HOME:-${IDEIL_REAL_HOME:-$HOME}/.elan}"
own="$(tr -d '[:space:]' <lean-toolchain)"
other="$(tr -d '[:space:]' <tests/fixtures/beam436/lean-toolchain)"
# dirname_of <toolchain>: elan's folder name for it (`/` → `--`, `:` → `---`)
dirname_of() { printf '%s' "$1" | sed 's|/|--|g; s|:|---|g'; }
[ -x "$real/toolchains/$(dirname_of "$other")/bin/lean" ] \
  || { echo "elan-default: SKIP ($other is not installed in $real)"; exit 0; }
[ -x "$real/toolchains/$(dirname_of "$own")/bin/lean" ] \
  || { echo "elan-default: FAIL ($own, the checkout's toolchain, is not installed in $real)"; exit 1; }

s="$(mktemp -d /tmp/ideil-elan-default.XXXXXX)"
# cleanup: the scratch folder made writable again and removed (rm never follows the links in it)
cleanup() { chmod -R u+w "$s" 2>/dev/null; rm -rf "$s"; }
trap cleanup EXIT
mkdir -p "$s/toolchains" "$s/bin" "$s/empty"
for d in "$real"/toolchains/*; do [ -d "$d" ] && ln -s "$d" "$s/toolchains/$(basename "$d")"; done
for b in "$real"/bin/*; do ln -s "$b" "$s/bin/$(basename "$b")"; done
printf 'default_toolchain = "%s"\ntelemetry = false\nversion = "12"\n\n[overrides]\n' "$other" >"$s/settings.toml"
chmod 0555 "$s/toolchains" "$s/bin"; chmod 0444 "$s/settings.toml"
touch "$s/start"; sleep 1
# PATH without the real ELAN_HOME's folders: only the scratch one can be reached
path="$(printf '%s' "$PATH" | tr ':' '\n' | grep -v -F "$real" | paste -sd: -)"
dead="http://127.0.0.1:9"  # the discard port: a proxy that refuses every connection
loopback="127.0.0.1,localhost,::1"  # reached directly, never through that proxy
# under <cmd...>: run it with the scratch ELAN_HOME and that PATH, nothing pinned beforehand, and the
# network denied to every program that honours the proxy variables (elan's downloads do): they point at
# the discard port of this machine, so a fetch fails at once and loudly instead of using the connection
# (the read-only folders alone would stop an install only after its download); the loopback names stay
# direct (NO_PROXY), so the suites' own servers on this machine are still reached
under() {
  env -u IDEIL_SUITE_TOOLCHAIN -u IDEIL_SUITE_TOOLCHAIN_DIR -u ELAN_TOOLCHAIN -u LEAN_SYSROOT \
    NO_PROXY="$loopback" no_proxy="$loopback" \
    HTTPS_PROXY="$dead" https_proxy="$dead" HTTP_PROXY="$dead" http_proxy="$dead" \
    ALL_PROXY="$dead" all_proxy="$dead" ELAN_HOME="$s" PATH="$path" "$@"
}
fails=()
v="$(cd "$s/empty" && under "$s/bin/lean" --version 2>&1)"
case "$v" in *"${other##*:v}"*) ;; *) fails+=("the scratch default answered '$v', not $other") ;; esac
v="$(cd "$s/empty" && under bash -c 'source "$1" 2>&1; lean --version' x "$root/scripts/env.sh" 2>&1)"
case "$v" in *"${own##*:v}"*) ;; *) fails+=("scripts/env.sh under the scratch default gave '$v', not $own") ;; esac
if [ ${#fails[@]} = 0 ]; then res="probes ok"; else res="probes failed"; fi
if [ $probe = 0 ] && [ ${#fails[@]} = 0 ]; then
  out="${ELAN_DEFAULT_OUT:-/tmp/ideil-elan-default-out.$(basename "$root")}"; mkdir -p "$out"
  res=""
  for t in "${suites[@]}"; do
    case "$t" in
      qa) under env IDEIL_QA_LOG_DIR="$out/qa" bash scripts/qa.sh --quick >"$out/qa.log" 2>&1
          line="$(grep -E '^QA (PASS|FAIL)' "$out/qa.log" | tail -1)"
          case "$line" in "QA PASS"*) res="$res qa=ok" ;; *) res="$res qa=FAIL"; fails+=("qa: ${line:-no summary} ($out/qa.log)") ;; esac ;;
      engine) under bash tests/engine/run.sh >"$out/engine.log" 2>&1; rc=$?
          line="$(grep -E '^engine tests:' "$out/engine.log" | tail -1)"
          if [ $rc = 0 ]; then res="$res engine=ok"; else res="$res engine=FAIL"; fails+=("engine: ${line:-exit $rc} ($out/engine.log)"); fi ;;
      pty) under python3 tests/pty/run_par.py --log-dir "$out/pty-shards" >"$out/pty.log" 2>&1; rc=$?
          line="$(grep -E '^(OK|FAILED)' "$out/pty.log" | tail -1)"
          if [ $rc = 0 ]; then res="$res pty=ok"; else res="$res pty=FAIL"; fails+=("pty: ${line:-exit $rc} ($out/pty.log)"); fi ;;
    esac
  done
  res="${res# }"
fi
written="$(find "$real/toolchains" "$real/bin" "$real/settings.toml" -newer "$s/start" 2>/dev/null | head -20)"
[ -z "$written" ] || fails+=("changed under the real $real (written through a link?): $(echo "$written" | paste -sd' ' -)")
if [ ${#fails[@]} -gt 0 ]; then
  printf '  %s\n' "${fails[@]}"
  echo "elan-default: FAIL (default $other in a scratch ELAN_HOME; $res)"; exit 1
fi
echo "elan-default: PASS (default $other in a scratch ELAN_HOME; $res; nothing changed under $real)"
