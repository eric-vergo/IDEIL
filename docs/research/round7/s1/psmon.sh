#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Research probe (round 7, S1 scale test): samples one process and all its descendants (the GUI and its
# engine workers, Lake, git) with ps until the process ends, one line per sample:
#   <ms since start> <root RSS MB> <root %CPU> <descendants: name:pid:RSS MB:%CPU …>
#   psmon.sh <pid> <out file> [interval ms, default 1000]
# Shell, not Lean: it samples other processes from outside with ps.
set -u
p="$1"; out="$2"; iv="${3:-1000}"
t0=$(perl -MTime::HiRes=time -e 'printf "%d", time*1000')
# tree(): the pids of $p's descendants (any depth), one per line
tree() {
  ps -axo pid=,ppid= | awk -v r="$p" '{ par[$1] = $2 } END {
    for (k in par) { q = k; while (q in par && q != r && q > 1) q = par[q]; if (q == r && k != r) print k } }'
}
while kill -0 "$p" 2>/dev/null; do
  now=$(perl -MTime::HiRes=time -e 'printf "%d", time*1000')
  me="$(ps -o rss=,%cpu= -p "$p" 2>/dev/null | awk '{ printf "%d %s", $1 / 1024, $2 }')"
  kids=""
  for k in $(tree); do
    kids="$kids$(ps -o ucomm=,rss=,%cpu= -p "$k" 2>/dev/null | awk -v k="$k" '{ n = split($1, a, "/"); printf "%s:%s:%d:%s ", a[n], k, $2 / 1024, $3 }')"
  done
  echo "$((now - t0)) $me $kids" >>"$out"
  perl -e "select(undef,undef,undef,$iv/1000)"
done
