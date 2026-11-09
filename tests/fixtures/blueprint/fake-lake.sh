#!/bin/sh
# Round 4 B1: a fake `lake` for the blueprint tests (tests/pty/test_b1.py, tests/gui/blueprint_build_mouse.txt
# through scripts/gui-smoke.sh). Installed by mkproj.sh as $ELAN_HOME/toolchains/<toolchain>/bin/lake, which
# `Ideil.Project.binDir` resolves for a project whose `lean-toolchain` names that toolchain.
#   lake exe vbp build --verbose [--serve]   progress lines, an `error: file:l:c:` line, then
#     - a `.slow` file in the project root: it is removed and a tagged python3 grandchild sleeps 60 s (a long
#       build to cancel; `pgrep -f $IDEIL_B1_TAG` finds a survivor);
#     - `--serve`: the site is written, `Preview URL: http://127.0.0.1:8123/` printed and a python3
#       grandchild (the real preview server is a grandchild of lake too) stays alive, its command line
#       tagged with $IDEIL_B1_TAG so `pgrep -f` finds an orphan;
#     - else: the site is written and the build exits 0.
#   lake build                               one line, exit 0.
#   anything else (`--no-build setup-file`, `env printenv`): exit 1 (the embedded engine runs without a search path).
case "$1" in
  exe)
    echo "Blueprint: starting html-multi build"
    echo "error: blueprint/Chapter.lean:3:1: unknown label 'thm:missing'"
    echo "Blueprint: finished html-multi in 12ms"
    if [ -e .slow ]; then
      rm -f .slow
      python3 -c "import time; time.sleep(60)  # ${IDEIL_B1_TAG:-ideil-b1}-build" &
      wait $!
      exit 0
    fi
    # round 4 B2: a site copied in beforehand (tests/fixtures/blueprint/_out) is kept, so a rebuild re-reads the same pages
    mkdir -p _out/site/html-multi
    [ -e _out/site/html-multi/index.html ] || printf '<html><body>fake blueprint</body></html>\n' > _out/site/html-multi/index.html
    case "$*" in
      *--serve*)
        echo "Preview URL: http://127.0.0.1:8123/"
        python3 -c "import time; time.sleep(600)  # ${IDEIL_B1_TAG:-ideil-b1}" &
        wait $!
        ;;
    esac
    exit 0 ;;
  build) echo "Build completed successfully."; exit 0 ;;
  *) exit 1 ;;
esac
