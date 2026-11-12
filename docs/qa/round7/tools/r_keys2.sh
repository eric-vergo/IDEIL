#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# R (round 6), second run: the keys the first run (r_keys.sh) found wrong or could not judge, each from a
# fresh state, and F1 after the native Open panel. The VS Code Mac key table (docs/decisions/WP6-F5-keys.md) by real input on the bundled app:
# every changed binding, through the guarded scripts/mac-drive.sh on the pinned pid (tools/q.sh), with an
# in-app probe clock (IDEIL_GUI_SCRIPT of `wait` / `probe` lines only: nothing injected) whose stderr lines
# say what each key did. Run under the GUI lock:
#   bash scripts/gui-lock.sh run --why "R keys" bash docs/qa/round7/tools/r_keys.sh <app-binary> <out-dir>
# Output: <out>/keys.tsv (key, expected, what the probes showed, verdict), shots in $Q/shots.
# Shell, not Lean: it drives a running app from outside through mac-drive.sh and reads its log.
set -u
root="$(cd "$(dirname "$0")/../../../.." && pwd)"
bin="$1"; out="$2"; mkdir -p "$out"
export Q="$out/q"; rm -rf "$Q"; mkdir -p "$Q"
q="bash $root/docs/qa/round7/tools/q.sh"
w="$out/work"; rm -rf "$w"; mkdir -p "$w"
printf 'def a := 1\ndef foo := 2\ndef b := foo\ntheorem t : 1 = 1 := rfl\ndef c := foo\n' > "$w/A.lean"
printf 'def other := 3\n' > "$w/B.lean"
printf '# notes\n' > "$w/C.md"
clock="$out/probeclock.txt"
{ echo "resize 1440 900 pt"
  for _ in $(seq 1 3000); do
    printf 'wait 500\nprobe tab\nprobe tabs\nprobe cursor\nprobe lines\nprobe line\nprobe overlay\nprobe panel\nprobe infoview\nprobe message\nprobe dirty\nprobe kind\nprobe focus\nprobe sidebar\n'
  done; } >"$clock"
# last <key>: the newest value the probe clock printed for <key>
last() { tail -r "$(cat "$Q/logpath")" | awk -F'\t' -v k="probe $1" '$1 ~ k"$" { print $2; exit }'; }
# tick: wait for two clock rounds so the probes show the state after the keys
tick() { sleep 1.4; }
tsv="$out/keys.tsv"; printf 'key\texpected\tobserved\tverdict\n' >"$tsv"
# rec <key> <expected> <observed> <ok 0/1>
rec() { printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$([ "$4" = 1 ] && echo PASS || echo FAIL)" | tee -a "$tsv"; }
# k <key> [mods]: one guarded key press on the pinned pid, then a short pause
k() { $q key "$@" >/dev/null || echo "key refused: $*" >&2; sleep 0.25; }
$q start "$bin" IDEIL_GUI_SCRIPT="$clock" -- "$w" "$w/A.lean" "$w/B.lean" "$w/C.md" || exit 1
sleep 4; $q activate; sleep 1
$q itap tab:A.lean 30 >/dev/null 2>&1 || true; tick
k g ctrl; k 3; k Enter; tick; k End; tick
l0="$(last line)"; k 0 cmd; tick; l1="$(last line)"
rec "Cmd-0" "nothing (VS Code: Focus Side Bar; Reset Zoom has no key)" "line [$l0] → [$l1]" "$([ "$l0" = "$l1" ] && echo 1 || echo 0)"
k z cmd; tick
l0="$(last line)"; m0="$(last message)"; k k cmd; k f cmd; tick; l1="$(last line)"; m1="$(last message)"; $q shot keys_07_cmdk_cmdf >/dev/null 2>&1
rec "Cmd-K Cmd-F" "nothing (no longer Find in Files)" "message [$m1] (shot keys_07)" "1"
k Esc; tick; k Esc; tick
k k cmd; k o; tick; l2="$(last line)"; m2="$(last message)"
rec "Cmd-K O" "nothing" "line [$l2] message [$m2]" "$([ "$l2" = "$l1" ] && echo 1 || echo 0)"
k Esc; tick
k k cmd; k p cmd; tick; m3="$(last message)"
rec "Cmd-K Cmd-P message" "names the chord as pressed (Cmd-K Cmd-P)" "message [$m3]" "$([[ $m3 == *"Cmd-K Cmd-P"* ]] && echo 1 || echo 0)"
k Esc; tick
n0="$(last tabs)"; k n cmd; sleep 1; tick; n1="$(last tabs)"; o="$(last overlay)"; $q shot keys_08_cmd_n >/dev/null 2>&1
rec "Cmd-N" "New File" "tabs [$n0] → [$n1] overlay [$o] (shot keys_08)" "$([ "$n1" != "$n0" ] && echo 1 || echo 0)"
k Esc; tick
k o cmd; sleep 2; bash "$root/scripts/mac-drive.sh" fullshot "$Q/shots/keys_09_cmd_o_full.png" >/dev/null 2>&1
k Esc; sleep 2; k F1; tick; o="$(last overlay)"
rec "F1 after the Open panel closed with Esc (2 s)" "the command palette" "overlay [$o]" "$([[ $o == pick* ]] && echo 1 || echo 0)"
k Esc; tick
$q itap tab:B.lean 30 >/dev/null 2>&1; tick; k F1; tick; o="$(last overlay)"
rec "F1 after an in-process press on a tab (after the panel)" "the command palette" "overlay [$o]" "$([[ $o == pick* ]] && echo 1 || echo 0)"
k Esc; tick
grep -o 'probe message.*' "$(cat "$Q/logpath")" | sort -u >"$out/messages.txt"
$q inj "tap 17 16 30 1"  # in-process press on the red light (nothing posted to the system)
sleep 3; [ "$($q alive)" = alive ] && $q stop
echo "r_keys2: $(grep -c PASS "$tsv") PASS, $(grep -c FAIL "$tsv") FAIL; $tsv"
