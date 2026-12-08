# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Source this as the FIRST command of a test script (before any `cd`, `shift` or `set --`):
#   source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"      # from scripts/
#   source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/crashpad-off.sh"   # from tests/<x>/
# On macOS it re-executes the calling script once under scripts/crashpad_off.py, which detaches
# the process tree from a crash handler inherited from the terminal (VS Code's Crashpad writes a
# 1-2 GiB dump for every test child that aborts).
# IDEIL_CRASHPAD_OFF=1 (set by the helper) makes the re-exec happen once per tree; nested scripts
# skip it. IDEIL_CRASHPAD_KEEP=1 keeps the inherited handler (to reproduce a dump on purpose).
# BASH_ENV and ENV are cleared before the re-exec, so the shell that runs the script again reads no
# start-up file of the user's.
# Exit status: none of its own; the re-exec replaces the calling process, and when it cannot re-exec
# it warns on stderr and returns so the caller carries on.
# Shell, not Lean: it is sourced into the calling shell scripts and replaces their process before
# anything runs. Test tooling only: nothing in the app sources this.
if [ "$(uname -s)" = Darwin ] && [ "${IDEIL_CRASHPAD_OFF:-}" != 1 ] && [ "${IDEIL_CRASHPAD_KEEP:-}" != 1 ]; then
  _cpo_py="$(command -v python3 || echo /usr/bin/python3)"
  _cpo_helper="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/crashpad_off.py"
  if [ -x "$_cpo_py" ] && [ -f "$_cpo_helper" ] && [ -f "$0" ]; then
    # the shell that runs the script again reads no start-up file of the user's (bash reads BASH_ENV,
    # sh reads ENV, before home-isolate.sh can clear them)
    unset BASH_ENV ENV
    exec "$_cpo_py" -I "$_cpo_helper" "${BASH:-bash}" "$0" "$@"
  fi
  echo "crashpad-off: cannot re-exec ($0); crash dumps from this run may reach the terminal's handler" >&2
  unset _cpo_py _cpo_helper
fi
