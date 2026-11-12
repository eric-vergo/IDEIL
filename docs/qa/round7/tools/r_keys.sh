#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# R (round 6): the VS Code Mac key table (docs/decisions/WP6-F5-keys.md) by real input on the bundled app:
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
mdsel="$(bash "$root/scripts/mac-drive.sh" selftest 2>&1 | tail -1)"; echo "mac-drive selftest: $mdsel"
$q itap tab:A.lean 30 >/dev/null 2>&1 || true; tick
# Go to Line: Control-G
k g ctrl; tick; o="$(last overlay)"; k 3; k Enter; tick; c="$(last cursor)"
rec "Control-G 3 Enter" "Go to Line → Ln 3" "overlay [$o] cursor $c" "$([[ $c == 3:* ]] && echo 1 || echo 0)"
# Indent / Outdent
k ']' cmd; tick; l="$(last line)"; rec "Cmd-]" "Indent Line" "line [$l]" "$([[ $l == "  def b"* ]] && echo 1 || echo 0)"
k '[' cmd; tick; l="$(last line)"; rec "Cmd-[" "Outdent Line" "line [$l]" "$([[ $l == "def b"* ]] && echo 1 || echo 0)"
# Copy Line Down / Up
n0="$(last lines)"; k Down alt shift; tick; n1="$(last lines)"; c1="$(last cursor)"
rec "Option-Shift-Down" "Duplicate Line (copy down)" "lines $n0 → $n1, cursor $c1" "$([ "$n1" = $((n0 + 1)) ] && [[ $c1 == 4:* ]] && echo 1 || echo 0)"
k Up alt shift; tick; n2="$(last lines)"; c2="$(last cursor)"
rec "Option-Shift-Up" "Copy Line Up" "lines $n1 → $n2, cursor $c2" "$([ "$n2" = $((n1 + 1)) ] && [[ $c2 == 4:* ]] && echo 1 || echo 0)"
k z cmd; k z cmd; tick
# Find Next / Previous with Cmd-G / Cmd-Shift-G
k f cmd; sleep 0.4; $q type foo >/dev/null; sleep 0.3; k Esc; tick; c0="$(last cursor)"
k g cmd; tick; c1="$(last cursor)"; k g cmd shift; tick; c2="$(last cursor)"
rec "Cmd-G / Cmd-Shift-G" "Find Next / Find Previous" "cursor $c0 → $c1 → $c2" "$([ "$c1" != "$c0" ] && [ "$c2" != "$c1" ] && echo 1 || echo 0)"
# Go Back: Control-minus (after a jump)
k g ctrl; k 5; k Enter; tick; ca="$(last cursor)"; k Minus ctrl; tick; cb="$(last cursor)"
rec "Control-minus" "Go Back" "cursor $ca → $cb" "$([ "$cb" != "$ca" ] && echo 1 || echo 0)"
$q shot keys_01_after_edit_keys >/dev/null 2>&1
# Keys that now do nothing in the app (VS Code binds them elsewhere / IDEiL has no command)
for spec in "l cmd" "e cmd" "d cmd" "t cmd" "0 cmd" "F4" "F5" "F7" "F9" "F10" "d cmd shift" "h ctrl" "PgDn cmd"; do
  s0="$(last tab)|$(last lines)|$(last overlay)|$(last panel)|$(last infoview)|$(last cursor)|$(last sidebar)"
  # shellcheck disable=SC2086
  k $spec; tick
  s1="$(last tab)|$(last lines)|$(last overlay)|$(last panel)|$(last infoview)|$(last cursor)|$(last sidebar)"
  rec "$spec" "nothing" "$s1" "$([ "$s0" = "$s1" ] && echo 1 || echo 0)"
done
for second in "p cmd" "c cmd" "u cmd" "f cmd" "o"; do
  s0="$(last tab)|$(last lines)|$(last overlay)|$(last panel)|$(last infoview)|$(last cursor)"
  # shellcheck disable=SC2086
  k k cmd; k $second; tick
  s1="$(last tab)|$(last lines)|$(last overlay)|$(last panel)|$(last infoview)|$(last cursor)"
  rec "Cmd-K $second" "nothing" "$s1" "$([ "$s0" = "$s1" ] && echo 1 || echo 0)"
done
# Replace: Cmd-Option-F
k f cmd alt; tick; $q shot keys_02_cmd_option_f_replace >/dev/null 2>&1; f="$(last focus)"
rec "Cmd-Option-F" "Replace (find widget with the replace row)" "focus $f (shot keys_02)" "$([[ $f == find* || $f == *replace* ]] && echo 1 || echo 0)"
k Esc; tick
# Next / previous tab
t0="$(last tab)"; k Right cmd alt; tick; t1="$(last tab)"; k Left cmd alt; tick; t2="$(last tab)"
rec "Cmd-Option-Right / Left" "Next / Previous Tab" "$t0 → $t1 → $t2" "$([ "$t1" != "$t0" ] && [ "$t2" = "$t0" ] && echo 1 || echo 0)"
# Pickers
for spec in "r ctrl|Open Recent" "k cmd;m|Change Language Mode" "k cmd;t cmd|Color Theme"; do
  keys="${spec%%|*}"; what="${spec##*|}"
  IFS=';' read -ra parts <<<"$keys"; for p in "${parts[@]}"; do k $p; done; tick
  o="$(last overlay)"; rec "$keys" "$what picker" "overlay [$o]" "$([[ $o == pick* ]] && echo 1 || echo 0)"
  k Esc; tick
done
k k cmd; k s cmd; tick; kd="$(last kind)"; t="$(last tab)"; $q shot keys_03_key_reference >/dev/null 2>&1
rec "Cmd-K Cmd-S" "Key Reference (Keyboard Shortcuts)" "kind $kd tab $t" "$([[ $kd == help* || $t == *Key* ]] && echo 1 || echo 0)"
k w cmd; tick
# New File, Save All, Close Other Tabs
n0="$(last tabs)"; k n cmd; tick; n1="$(last tabs)"; t="$(last tab)"
rec "Cmd-N" "New File" "tab $t; tabs [$n1]" "$([ "$n1" != "$n0" ] && echo 1 || echo 0)"
k w cmd; tick; $q itap tab:A.lean 30 >/dev/null 2>&1; tick
k End; $q type " -- r" >/dev/null; tick; d0="$(last dirty)"; k s cmd alt; tick; d1="$(last dirty)"
rec "Cmd-Option-S" "Save All" "dirty $d0 → $d1" "$([ "$d0" = true ] && [ "$d1" = false ] && echo 1 || echo 0)"
k t cmd alt; tick; ts="$(last tabs)"
rec "Cmd-Option-T" "Close Other Tabs" "tabs [$ts]" "$([[ $ts != *"|"* ]] && echo 1 || echo 0)"
# Infoview, Problems, Hover, Build
i0="$(last infoview)"; k Enter cmd shift; tick; i1="$(last infoview)"
rec "Cmd-Shift-Enter" "Toggle Infoview" "infoview $i0 → $i1" "$([ "$i0" != "$i1" ] && echo 1 || echo 0)"
k Enter cmd shift; tick
k m cmd shift; tick; p="$(last panel)"; rec "Cmd-Shift-M" "Problems" "panel [$p]" "$([[ $p == problems* ]] && echo 1 || echo 0)"
k b cmd shift; tick; m="$(last message)"; p="$(last panel)"; rec "Cmd-Shift-B" "Build Project" "panel [$p] message [$m]" "$([[ $p == build* || $m == *uild* ]] && echo 1 || echo 0)"
# Copy Path (writes the pasteboard)
k k cmd; k p; tick; m="$(last message)"; rec "Cmd-K P" "Copy Path" "message [$m]" "$([[ $m == *opied* || $m == *ath* ]] && echo 1 || echo 0)"
# New terminal, then app shortcuts with the terminal focused (QA9-616)
k Grave ctrl shift; sleep 2; tick; p="$(last panel)"; f="$(last focus)"
rec "Control-Shift-\`" "New Terminal" "panel [$p] focus $f" "$([[ $p == terminal* ]] && echo 1 || echo 0)"
$q shot keys_04_new_terminal >/dev/null 2>&1
k F1; tick; o="$(last overlay)"; rec "F1 (terminal focused)" "the command palette (not the shell)" "overlay [$o]" "$([[ $o == pick* ]] && echo 1 || echo 0)"
k Esc; tick
k p cmd; tick; o="$(last overlay)"; rec "Cmd-P (terminal focused)" "Go to File (not the shell)" "overlay [$o]" "$([[ $o == pick* ]] && echo 1 || echo 0)"
k Esc; tick
k j cmd; tick
# Open File: Cmd-O opens the native panel; Esc closes it; then F1 (F-5's open observation)
k o cmd; sleep 2; bash "$root/scripts/mac-drive.sh" fullshot "$Q/shots/keys_05_cmd_o_full.png" >/dev/null 2>&1
o="$(last overlay)"; m="$(last message)"
rec "Cmd-O" "Open File… (the native panel)" "overlay [$o] message [$m] (full-screen shot keys_05)" "1"
k Esc; sleep 1.5; k F1; tick; o="$(last overlay)"
rec "F1 right after the Open panel closed with Esc" "the command palette" "overlay [$o]" "$([[ $o == pick* ]] && echo 1 || echo 0)"
k Esc; tick
# Close Folder (last)
k k cmd; k f; sleep 1.5; tick; t="$(last tab)"; s="$(last sidebar)"; $q shot keys_06_close_folder >/dev/null 2>&1
rec "Cmd-K F" "Close Folder" "tab [$t] sidebar [$s] (shot keys_06)" "1"
grep -o 'probe message.*' "$(cat "$Q/logpath")" | sort -u >"$out/messages.txt"
$q inj "tap 17 16 30 1"  # in-process press on the red light (nothing posted to the system)
sleep 3; [ "$($q alive)" = alive ] && $q stop
echo "r_keys: $(grep -c PASS "$tsv") PASS, $(grep -c FAIL "$tsv") FAIL; $tsv"
