#!/bin/bash
# build helper
set -e
greet() {
  local who="$1"
  echo "hello ${who} from $HOME"
}
function cleanup {
  rm -rf '/tmp/x'
}
if [ -d "$HOME" ]; then
  greet world 42
fi
for f in *.lean; do echo $f; done
