#!/bin/bash
# Run ideil, then report exit status and terminal mode, then wait so the harness can read.
cd "$(dirname "$0")/../../../.."
export PATH=/opt/lean/lean-4.35.0-linux/bin:$PATH
printf 'BEFORE: %s\n' "$(stty -g)"
./.lake/build/bin/ideil "$@"
rc=$?
echo "EXIT=$rc"
s=$(stty -a | tr '\n' ' ')
case "$s" in *" -icanon"*) echo "TTY: RAW (icanon off)";; *) echo "TTY: cooked";; esac
case "$s" in *" -echo "*) echo "ECHO: off";; *) echo "ECHO: on";; esac
printf 'AFTER:  %s\n' "$(stty -g)"
sleep 30
