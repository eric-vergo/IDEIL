# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Sourced by the VS Code harness scripts (fetch.sh, run.sh) after scripts/crashpad-off.sh and
# scripts/home-isolate.sh. It removes from the environment everything that connects a process to the
# owner's running VS Code: the agents' shell runs inside it, so it inherits VSCODE_* (its git IPC
# handle, its CLI hook when present), ELECTRON_*, GIT_ASKPASS (its askpass helper) and TERM_PROGRAM.
# A scratch copy started with those would talk to the owner's instance. It also sets the paths of the
# scratch folder (VSCODE_SCRATCH, default /tmp/ideil-vscode: outside the home folder; a reboot
# empties /tmp and fetch.sh re-creates it from the pinned URLs and SHA-256s), and refuses one inside
# the account's home (vscode_outside_home: the home read from the account database, not from HOME).
# Exit status: 1 when the scratch folder is inside the home (the sourcing scripts then stop), else 0.
# Shell, not Lean: it changes the calling shell's environment before the copy is started.

# Unsets every variable that points at the owner's VS Code.
vscode_isolate_env() {
  local v
  for v in $(env | sed -n -E 's/^((VSCODE|ELECTRON)_[A-Za-z0-9_]*)=.*/\1/p'); do unset "$v"; done
  unset GIT_ASKPASS TERM_PROGRAM TERM_PROGRAM_VERSION
}
# vscode_outside_home <dir> <what>: 0 when <dir> (resolved, also when not created yet) lies outside the account's
# home; else says so on stderr and returns 1.
vscode_outside_home() {
  python3 -I -c '
import os, pwd, sys
h = os.path.realpath(pwd.getpwuid(os.getuid()).pw_dir)
d = os.path.realpath(os.path.abspath(sys.argv[1]))
sys.exit(1 if d == h or d.startswith(h + os.sep) else 0)' "$1" && return 0
  echo "vscode harness: $2 $1 is inside the home folder; use a folder under /tmp" >&2
  return 1
}
_vi_scratch="${VSCODE_SCRATCH:-}"  # the caller's choice, kept across the clean-up of VSCODE_* below
vscode_isolate_env
export VSCODE_SCRATCH="${_vi_scratch:-/tmp/ideil-vscode}"
unset _vi_scratch
vscode_outside_home "$VSCODE_SCRATCH" VSCODE_SCRATCH
