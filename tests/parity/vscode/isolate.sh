# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Sourced by the VS Code harness scripts (fetch.sh, run.sh) after scripts/crashpad-off.sh and
# scripts/home-isolate.sh. It removes from the environment everything that connects a process to the
# owner's running VS Code: the agents' shell runs inside it, so it inherits VSCODE_* (its git IPC
# handle, its CLI hook when present), ELECTRON_*, GIT_ASKPASS (its askpass helper) and TERM_PROGRAM.
# A scratch copy started with those would talk to the owner's instance. It also sets the paths of the
# scratch folder (VSCODE_SCRATCH, default /tmp/ideil-vscode: outside the home folder; a reboot
# empties /tmp and fetch.sh re-creates it from the pinned URLs and SHA-256s).
# Exit status: none of its own (it is sourced).
# Shell, not Lean: it changes the calling shell's environment before the copy is started.

# Unsets every variable that points at the owner's VS Code.
vscode_isolate_env() {
  local v
  for v in $(env | sed -n -E 's/^((VSCODE|ELECTRON)_[A-Za-z0-9_]*)=.*/\1/p'); do unset "$v"; done
  unset GIT_ASKPASS TERM_PROGRAM TERM_PROGRAM_VERSION
}
vscode_isolate_env
export VSCODE_SCRATCH="${VSCODE_SCRATCH:-/tmp/ideil-vscode}"
