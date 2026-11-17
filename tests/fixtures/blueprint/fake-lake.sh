#!/bin/sh
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# A fake `lake` for the blueprint tests (tests/pty/test_blueprint_commands.py, tests/gui/blueprint_build_mouse.txt
# through scripts/gui-smoke.sh). Installed by mkproj.sh as $ELAN_HOME/toolchains/<toolchain>/bin/lake, which
# `Ideil.Project.binDir` resolves for a project whose `lean-toolchain` names that toolchain.
#   lake exe vbp build --verbose [--serve]   progress lines, an `error: file:l:c:` line, then
#     - a `.slow` file in the project root: it is removed and a tagged python3 grandchild sleeps 60 s (a long
#       build to cancel; `pgrep -f $IDEIL_FAKE_SERVER_TAG` finds a survivor);
#     - `--serve`: the site is written, `Preview URL: http://127.0.0.1:8123/` printed and a python3
#       grandchild (the real preview server is a grandchild of lake too) stays alive, its command line
#       tagged with $IDEIL_FAKE_SERVER_TAG so `pgrep -f` finds an orphan; its process id (and the slow build's)
#       is appended to $IDEIL_FAKE_SERVER_PIDFILE when that is set, so a runner can stop exactly these;
#     - else: the site is written and the build exits 0.
#   lake build                               one line, exit 0.
#   lake --no-build setup-file <file>        Lake's answer for a file without imports of the project or options.
#   anything else (`env printenv`): exit 1.
# Every invocation is appended to $IDEIL_FAKE_LAKE_LOG when set (`lake <args>`: "no vbp ran" is
# asserted on it); a `.sleep` file in the project root makes `vbp build` sleep that many seconds first (a build
# long enough to see `rebuilding`); a `.change` file names a site page (`Two/index.html`) the build rewrites with
# new bytes (a page a rebuild changed), then is removed. `.change2` becomes `.change` for the build
# after; a `FAIL` in a blueprint/*.lean file makes `vbp build` print an error and exit 1.
# `lake exe vbp build --verbose … --resident` is a resident session: one build, the line
# `vbp resident: done exit=0 mode=full …`, then one build per stdin line (`request <line>` appended to
# $IDEIL_FAKE_LAKE_LOG, `mode=chapters` for `build`, `mode=full` for `build --full`) until EOF; its pid
# goes to `.resident.pid` in the project root.
# Shell, not Lean: it stands in for a program the app spawns (lake), so it has to be an executable
# script that tests put on the toolchain path; it must not depend on a built IDEiL.
[ -n "${IDEIL_FAKE_LAKE_LOG:-}" ] && echo "lake $*" >> "$IDEIL_FAKE_LAKE_LOG"
case "$*" in
  *--resident*)
    echo $$ > .resident.pid
    # site: write the fake built site under _out/site/html-multi (an index.html when missing and a
    # fresh blueprint-manifest.json carrying the current time in nanoseconds).
    site() {
      mkdir -p _out/site/html-multi/-verso-data
      [ -e _out/site/html-multi/index.html ] || printf '<html><body>fake blueprint</body></html>\n' > _out/site/html-multi/index.html
      printf '{"built": "%s"}\n' "$(date +%s%N)" > _out/site/html-multi/-verso-data/blueprint-manifest.json
    }
    echo "Blueprint: starting html-multi build"
    site
    echo "vbp resident: done exit=0 mode=full ms=5 chapters="
    while read -r line; do
      [ -n "${IDEIL_FAKE_LAKE_LOG:-}" ] && echo "request $line" >> "$IDEIL_FAKE_LAKE_LOG"
      echo "vbp resident: elaborating Chapter in-process"
      site
      case "$line" in
        "build --full") echo "vbp resident: done exit=0 mode=full ms=9 chapters=" ;;
        *) echo "vbp resident: done exit=0 mode=chapters ms=2 chapters=Chapter" ;;
      esac
    done
    rm -f .resident.pid
    exit 0 ;;
esac
case "$1" in
  exe)
    echo "Blueprint: starting html-multi build"
    echo "error: blueprint/Chapter.lean:3:1: unknown label 'thm:missing'"
    echo "Blueprint: finished html-multi in 12ms"
    if [ -e .slow ]; then
      rm -f .slow
      python3 -c "import time; time.sleep(60)  # ${IDEIL_FAKE_SERVER_TAG:-ideil-fakebp}-build" &
      [ -z "${IDEIL_FAKE_SERVER_PIDFILE:-}" ] || echo $! >>"$IDEIL_FAKE_SERVER_PIDFILE"
      wait $!
      exit 0
    fi
    if [ -e .sleep ]; then sleep "$(cat .sleep)"; fi
    # a chapter whose text says FAIL makes the build fail (the rebuild-failed banner)
    if grep -q FAIL blueprint/*.lean 2>/dev/null; then echo "error: blueprint/Chapter.lean:2:1: FAIL"; exit 1; fi
    # a site copied in beforehand (tests/fixtures/blueprint/_out) is kept, so a rebuild re-reads the same pages
    mkdir -p _out/site/html-multi/-verso-data
    [ -e _out/site/html-multi/index.html ] || printf '<html><body>fake blueprint</body></html>\n' > _out/site/html-multi/index.html
    # every build rewrites the manifest (the site stamp), a `.change` page gets new bytes
    printf '{"built": "%s"}\n' "$(date +%s)" > _out/site/html-multi/-verso-data/blueprint-manifest.json
    if [ -e .change ]; then p="_out/site/html-multi/$(cat .change)"; mkdir -p "$(dirname "$p")"; echo "<!-- rebuilt $(date +%s%N) -->" >> "$p"; rm -f .change; fi
    [ -e .change2 ] && mv .change2 .change  # the next build's changed page
    case "$*" in
      *--serve*)
        echo "Preview URL: http://127.0.0.1:8123/"
        python3 -c "import time; time.sleep(600)  # ${IDEIL_FAKE_SERVER_TAG:-ideil-fakebp}" &
        [ -z "${IDEIL_FAKE_SERVER_PIDFILE:-}" ] || echo $! >>"$IDEIL_FAKE_SERVER_PIDFILE"
        wait $!
        ;;
    esac
    exit 0 ;;
  build) echo "Build completed successfully."; exit 0 ;;
  --no-build)
    # `lake --no-build setup-file <file>`: Lake's answer for a file that imports nothing of the project
    # and sets no options, so the editor checks the fixture's files as a project's (a failed lookup
    # leaves a file "checked without the project's settings", which is not what these tests are about)
    case "${2:-}" in
      setup-file) echo '{"dynlibs":[],"importArts":{},"isModule":false,"name":"A","options":{},"package":"p","plugins":[]}'; exit 0 ;;
      *) exit 1 ;;
    esac ;;
  *) exit 1 ;;
esac
