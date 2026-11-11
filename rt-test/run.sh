#!/usr/bin/env bash
# WP-10 differential test + microbenchmark: the same compiled rt-test object linked twice.
#   stock : Lake's `rt-test` exe (static libleanrt.a: mimalloc + C++ lean_dec_ref_cold)
#   ideil : the same RtTest.c.o.export, linked with libideil_IdeilSys.a (Lean-written allocator
#           and deletion loop), c/ideil_rt_glue.c, and a copy of libleanrt.a in which
#           mimalloc.cpp.o's definitions of the overridden names are renamed to *_stock and
#           object.cpp.o's are weakened, so every call site binds to the glue.
# Usage: bash rt-test/run.sh [bench-objects-per-round]   (default 1000000)
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -f scripts/env.sh ]; then source scripts/env.sh; fi
N="${1:-1000000}"
TC="$(lean --print-prefix)"
OUT=.lake/build/rt-test
mkdir -p "$OUT/rt"
OBJCOPY="$(command -v llvm-objcopy || true)"
[ -n "$OBJCOPY" ] || OBJCOPY=/opt/homebrew/opt/llvm/bin/llvm-objcopy
[ -x "$OBJCOPY" ] || { echo "run.sh: llvm-objcopy not found (brew install llvm)"; exit 1; }

lake build rt-test IdeilSys:static --wfail >/dev/null

# 1. Patched copy of the static runtime.
rm -f "$OUT"/rt/*.o
(cd "$OUT/rt" && "$TC/bin/llvm-ar" x "$TC/lib/lean/libleanrt.a")
ren=()
for s in lean_alloc_small_object_core mi_malloc mi_free mi_free_size; do
  ren+=(--redefine-sym="_$s=_${s}_stock"); done
"$OBJCOPY" "${ren[@]}" "$OUT/rt/mimalloc.cpp.o"
"$OBJCOPY" --weaken-symbol=_lean_alloc_object --weaken-symbol=_lean_free_object \
  --weaken-symbol=_lean_dec_ref_cold "$OUT/rt/object.cpp.o"
rm -f "$OUT/libleanrt.a"
"$TC/bin/llvm-ar" rcs "$OUT/libleanrt.a" "$OUT"/rt/*.o

# 2. Glue and link (flags as in Lake's rt-test.rsp; our -L comes first so -lleanrt is the copy).
cc -c -O2 -I "$TC/include" -o "$OUT/ideil_rt_glue.o" c/ideil_rt_glue.c
MACOSX_DEPLOYMENT_TARGET=99.0 "$TC/bin/clang" -o "$OUT/rt-test-ideil" \
  .lake/build/ir/RtTest.c.o.export "$OUT/ideil_rt_glue.o" .lake/build/lib/libideil_IdeilSys.a \
  -L "$OUT" -L "$TC/lib/lean" --sysroot "$TC" -L "$TC/lib" -L "$TC/lib/libc" -fuse-ld=lld \
  -lleancpp -lInit -lStd -lLean -lleanrt -lc++ -lgmp -luv -lssl -lcrypto -Wl,-dead_strip
STOCK=.lake/build/bin/rt-test
ideil_bin="$OUT/rt-test-ideil"

echo "== which definitions the ideil binary contains (nm; *_stock absent = dead-stripped, unreachable)"
nm "$ideil_bin" | grep -E ' _(lean_alloc_small_object_core|mi_malloc|mi_free|mi_free_size|lean_alloc_object|lean_free_object|lean_dec_ref_cold|ideil_sys_[a-z_]+)(_stock)?$' \
  | awk '{print "  " $2 " " $3}' | sort -k2
echo
echo "== workload, stock runtime"
"$STOCK" > "$OUT/stock.out"
cat "$OUT/stock.out"
echo "== workload, IdeilSys allocator + lean_dec_ref_cold"
"$ideil_bin" > "$OUT/ideil.out" 2> "$OUT/ideil.err"
cat "$OUT/ideil.out"
cat "$OUT/ideil.err"
if cmp -s "$OUT/stock.out" "$OUT/ideil.out"; then echo "== diff verdict: IDENTICAL"; else
  echo "== diff verdict: DIFFERENT"; diff "$OUT/stock.out" "$OUT/ideil.out" || true; exit 1; fi
echo
echo "== microbenchmark ($N objects per round; best of 3 runs per runtime; $(uname -m), $(sysctl -n machdep.cpu.brand_string 2>/dev/null || uname -s))"
best() { # $1 = binary; prints the per-pattern minimum over 3 runs
  for _ in 1 2 3; do "$1" bench "$N" 2>/dev/null | tail -n +2; done |
    awk -F'\t' '{ if (!($1 in ms) || $3 < ms[$1]) { ms[$1]=$3; ns[$1]=$4; ob[$1]=$2; ck[$1]=$5 }
                  if (!($1 in ord)) { ord[$1]=++k; name[k]=$1 } }
      END { for (i=1;i<=k;i++) { p=name[i]; print p "\t" ob[p] "\t" ms[p] "\t" ns[p] "\t" ck[p] } }'
}
best "$STOCK" > "$OUT/bench.stock"
best "$ideil_bin" > "$OUT/bench.ideil"
printf '| %-14s | %9s | %9s | %12s | %9s | %12s | %6s | %s |\n' pattern objects "stock ms" "stock ns/op" "ideil ms" "ideil ns/op" ratio checksums
printf '|%s|\n' "----------------|-----------|-----------|--------------|-----------|--------------|--------|----------"
paste "$OUT/bench.stock" "$OUT/bench.ideil" | awk -F'\t' '{
  same = ($5 == $10) ? "equal" : "DIFFER"
  printf "| %-14s | %9s | %9s | %12.2f | %9s | %12.2f | %6.2f | %s |\n", $1, $2, $3, $4, $8, $9, $9 / $4, same }'
