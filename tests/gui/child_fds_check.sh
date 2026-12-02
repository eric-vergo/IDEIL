#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# What a hidden GUI instance's children hold, and what is left of a build when the app is killed.
# gui-drive.sh runs tests/gui/child_fds_flow.txt (hidden, no lock) on the fake blueprint project of
# tests/fixtures/blueprint/mkproj.sh with the supervised engine. Once the build's python3 grandchild runs,
# lsof reads the engine worker's and the grandchild's descriptors: neither may hold any file of the app's
# that the app holds without close-on-exec (the Metal libraries and the per-user Metal shader cache are
# such files), nor any Metal file at all. Then the app gets SIGKILL and, one second later, no process of
# the build's process group (found by its number from the fake lake's pid, never by a name) may be left.
#   bash tests/gui/child_fds_check.sh      (gui-smoke flow `child_fds`)
# Exit 0 when every check holds; the lsof listings are in the scratch folder named on failure.
# Shell, not Lean: it launches the built app and reads its children from outside with lsof and ps.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/crashpad-off.sh"
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
w="$(mktemp -d /tmp/ideil-childfds.XXXXXX)"
bash tests/fixtures/blueprint/mkproj.sh "$w" >/dev/null || { echo "child_fds: FAIL (mkproj)"; exit 1; }
gui=""; group=""; drive=""
# fail <why>: print why and the scratch folder, end what this run started, exit 1.
fail() {
  echo "child_fds: FAIL ($1; listings in $w)"
  [ -n "$gui" ] && kill -9 "$gui" 2>/dev/null
  [ -n "$group" ] && for p in $(members "$group"); do kill -9 "$p" 2>/dev/null; done
  [ -n "$drive" ] && wait "$drive" 2>/dev/null
  exit 1
}
# kids <pid>: every process below <pid> by parent links (one ps snapshot), one `pid comm` per line.
kids() {
  ps -A -o pid=,ppid=,comm= | awk -v root="$1" '{ par[$1] = $2; n = $3; sub(/.*\//, "", n); name[$1] = n }
    END { for (p in par) { q = p; while (q in par && q != root && q > 1) q = par[q]; if (q == root && p != root) print p, name[p] } }'
}
# members <pgid>: the pids in process group <pgid>.
members() { ps -A -o pid=,pgid= | awk -v g="$1" '$2 == g { print $1 }'; }
# loose <pid>: the names of <pid>'s files and devices above 2 that it holds without close-on-exec (lsof's
# field output: G is `<open flags>;<descriptor flags>` in hex, FD_CLOEXEC being 0x1), /dev/null aside.
loose() { lsof -nP -a -p "$1" +fg -F ftGn 2>/dev/null | awk '/^f/ { fd = substr($0, 2); t = ""; g = "" }
  /^t/ { t = substr($0, 2) } /^G/ { split(substr($0, 2), a, ";"); g = a[2] }
  /^n/ { cx = (g ~ /^0x/) && (index("13579bdfBDF", substr(g, length(g), 1)) > 0)
         if (fd ~ /^[0-9]+$/ && fd > 2 && (t == "REG" || t == "CHR") && !cx && $0 != "n/dev/null") print substr($0, 2) }' | sort -u; }
# names <pid>: the names of all of <pid>'s files.
names() { lsof -nP -a -p "$1" -F n 2>/dev/null | sed -n 's/^n//p' | sort -u; }
# the pinned toolchain first (the fake ELAN_HOME has none that runs); PATH may hold spaces, so it is
# exported here rather than passed in GUI_DRIVE_ENV
[ -n "${IDEIL_SUITE_TOOLCHAIN_DIR:-}" ] && export PATH="$IDEIL_SUITE_TOOLCHAIN_DIR/bin:$PATH"
GUI_DRIVE_OUT="$w/out" GUI_DRIVE_WORK="$w/proj" GUI_DRIVE_TIMEOUT=150 \
  GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=supervised ELAN_HOME=$w/elan IDEIL_OPEN_URL=$w/open.sh" \
  bash scripts/gui-drive.sh tests/gui/child_fds_flow.txt tests/fixtures/blueprint/A.lean >"$w/drive.out" 2>&1 &
drive=$!
for _ in $(seq 1 600); do
  [ -z "$gui" ] && for p in $(pgrep -f "$w/proj/A.lean" 2>/dev/null); do
    [ "$(ps -o comm= -p "$p" | sed 's|.*/||')" = "$IDEIL_GUI_TARGET" ] && gui="$p"
  done
  if [ -n "$gui" ] && [ ! -e "$w/proj/.slow" ] && kids "$gui" | grep -q ' [Pp]ython'; then
    kids "$gui" | grep -q ' ideil-engine' && break
  fi
  kill -0 "$drive" 2>/dev/null || fail "the flow ended before the build's grandchild and the worker ran: $(tail -3 "$w/drive.out")"
  sleep 0.25
done
[ -n "$gui" ] || fail "no app found"
kids "$gui" >"$w/kids.txt"
worker="$(awk '$2 ~ /^ideil-engine/ { print $1; exit }' "$w/kids.txt")"
grand="$(awk '$2 ~ /^[Pp]ython/ { print $1; exit }' "$w/kids.txt")"
lake="$(ps -o ppid= -p "${grand:-0}" | tr -d ' ')"  # the fake lake: the grandchild's parent
[ -n "$worker" ] && [ -n "$grand" ] && [ -n "$lake" ] || fail "worker '$worker', grandchild '$grand', lake '$lake' in $(tr '\n' ';' <"$w/kids.txt")"
loose "$gui" >"$w/gui-loose.txt"
for who in worker grand; do
  pid="${!who}"; names "$pid" >"$w/$who-names.txt"
  held="$(grep -Fxf "$w/gui-loose.txt" "$w/$who-names.txt" | grep -v '^/dev/null$')"
  [ -z "$held" ] || fail "the $who ($pid) holds the app's descriptors: $(echo "$held" | tr '\n' ' ')"
  metal="$(grep -E 'com\.apple\.metal|\.metallib' "$w/$who-names.txt")"
  [ -z "$metal" ] || fail "the $who ($pid) holds Metal files: $(echo "$metal" | tr '\n' ' ')"
done
echo "child_fds: the worker and the build's grandchild hold none of the app's $(wc -l <"$w/gui-loose.txt" | tr -d ' ') loose files"
group="$(ps -o pgid= -p "$lake" | tr -d ' ')"
[ -n "$group" ] && [ "$group" != "$(ps -o pgid= -p "$gui" | tr -d ' ')" ] || fail "the build is not in a group of its own ($group)"
kill -9 "$gui"
left=""
for _ in $(seq 1 50); do left="$(members "$group")"; [ -z "$left" ] && break; sleep 0.02; done
[ -z "$left" ] || fail "processes of the build's group $group left 1 s after SIGKILL of the app: $(echo "$left" | tr '\n' ' ')"
gui=""; group=""
wait "$drive" 2>/dev/null
echo "child_fds: SIGKILL of the app ended the build's process group within 1 s"
rm -rf "$w"
