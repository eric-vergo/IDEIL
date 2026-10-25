#!/usr/bin/env bash
# WP-10 purity check: the C that Lean emits for the IdeilSys modules
# (.lake/build/ir/IdeilSys/*.c) must make no runtime calls in any function body that the
# allocator / refcount path can execute.
#
# Whitelisted function bodies (and why):
#   *___boxed            Lean emits a boxed-calling-convention wrapper for every declaration so
#                        closures and the interpreter can call it. They unbox arguments and box
#                        the result (lean_unbox_*, lean_box_*, lean_dec). The C glue calls only the
#                        unboxed `ideil_sys_*` exports, so no wrapper is reachable from it.
#   initialize_IdeilSys* Module initialisation (lean_io_result_mk_ok, lean_dec_ref of the Init
#                        result). The override build of rt-test never runs it: the IdeilSys
#                        modules have no globals the hot path reads, and nothing imports them there.
# Every other body may name only scalar primitives, lean_{uint8,uint16,uint32,uint64,usize,bool}_*
# (an allow-list); the task's deny-list (lean_alloc, lean_free, lean_inc, lean_dec, lean_box,
# lean_unbox, lean_mk_string, lean_nat_, lean_ctor_, plus lean_int_/apply/closure/array/string/
# sarray/io_/mark_persistent) is reported by name on top of it. Once-cells (closed-term caching,
# `*_once(`) are denied too: a cached load or mmap would be a bug.
#
# `bash scripts/sys-purity.sh --self-test` feeds the scanner a body with violations and checks
# that it fails.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -f scripts/env.sh ]; then source scripts/env.sh; fi

# Lean's C emitter puts a definition's signature and `{` on one line and the closing `}` alone.
SCAN='
function report(msg) { printf "%s:%d: %s: %s\n", FILENAME, NR, fn, msg; bad = 1 }
/^(LEAN_EXPORT |static )?[A-Za-z_0-9]+[ *]+[A-Za-z_0-9]+\(.*\)\{$/ {
  fn = $0; sub(/\(.*/, "", fn); sub(/.*[ *]/, "", fn); inbody = 1; nfun++
  skip = (fn ~ /___boxed$/ || fn ~ /^initialize_IdeilSys/)
  if (skip) nskip++
  next
}
inbody && /^}$/ { inbody = 0; next }
inbody && !skip {
  line = $0
  if (line ~ /lean_(alloc|free|inc|dec|box|unbox|mk_string|nat_|int_|ctor_|apply|closure|array|string|sarray|io_|mark_persistent)/ || line ~ /_once\(/)
    report("denied runtime call: " line)
  while (match(line, /lean_[a-z_0-9]+/)) {
    id = substr(line, RSTART, RLENGTH); line = substr(line, RSTART + RLENGTH)
    if (id !~ /^lean_(uint8|uint16|uint32|uint64|usize|bool)_[a-z_0-9]+$/) report("not a scalar primitive: " id)
  }
}
END { printf "SUMMARY %d %d %d\n", nfun, nskip, bad + 0 }'

scan() { # $1 = file; prints findings and a verdict line; returns 1 on violations
  local out nfun nskip bad verdict=ok
  out=$(awk "$SCAN" "$1")
  echo "$out" | grep -v '^SUMMARY' || true
  read -r _ nfun nskip bad <<<"$(echo "$out" | grep '^SUMMARY')"
  if [ "$bad" = 1 ]; then verdict=FAIL; fi
  printf 'sys-purity: %-34s %3d function bodies, %3d whitelisted (boxed/init), %s\n' \
    "$1" "$nfun" "$nskip" "$verdict"
  [ "$bad" = 0 ]
}

if [ "${1:-}" = "--self-test" ]; then
  tmp=$(mktemp -d)
  printf '%s\n' 'LEAN_EXPORT size_t f(size_t v_a_1_){' 'x = lean_usize_add(v_a_1_, 1);' \
    'o = lean_alloc_ctor(0, 1, 0);' 'n = lean_nat_add(a, b);' '}' \
    'LEAN_EXPORT lean_object* f___boxed(lean_object* a){' 'lean_dec(a);' '}' > "$tmp/bad.c"
  if scan "$tmp/bad.c"; then echo "sys-purity self-test: FAIL (violations not caught)"; exit 1; fi
  echo "sys-purity self-test: PASS (violations caught, boxed wrapper skipped)"
  rm -rf "$tmp"; exit 0
fi

lake build IdeilSys --wfail >/dev/null
shopt -s nullglob
files=(.lake/build/ir/IdeilSys/*.c)
if [ ${#files[@]} -eq 0 ]; then echo "sys-purity: no emitted C under .lake/build/ir/IdeilSys"; exit 1; fi
fail=0
for f in "${files[@]}"; do scan "$f" || fail=1; done
if [ $fail = 0 ]; then echo "sys-purity: PASS"; else echo "sys-purity: FAIL"; exit 1; fi
