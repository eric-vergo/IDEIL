#!/usr/bin/env bash
# WP-12 acceptance: ideil-native compiles the scalar corpus to arm64 Mach-O from Lean IR.
#  1. encoding oracle: llvm-mc assembles our textual twin; __text must be byte-identical,
#     and the relocation tables must match
#  2. llvm-objdump must parse corpus.o (headers, sections, symbols, disassembly)
#  3. differential run: driver.c calls c_fN (Lean C backend) and n_fN (our object) and compares
#  4. split link: the same functions as two objects (roots / helpers), so every root->helper
#     call is an ARM64_RELOC_BRANCH26 that ld resolves; same oracle checks, same driver
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -f scripts/env.sh ]; then source scripts/env.sh; fi
if [ -d /opt/homebrew/opt/llvm/bin ]; then export PATH="$PATH:/opt/homebrew/opt/llvm/bin"; fi
for t in llvm-mc llvm-objdump llvm-objcopy llvm-nm; do
  command -v "$t" >/dev/null || { echo "run.sh: $t not found (brew install llvm)"; exit 1; }; done
[ "$(uname -s)-$(uname -m)" = "Darwin-arm64" ] || { echo "run.sh: needs macOS on arm64"; exit 1; }
TC="$(lean --print-prefix)"
# Apple clang/ld (env.sh puts the Lean toolchain's clang, which has no libc headers, first)
CC=/usr/bin/clang
OUT=native-test/out
mkdir -p "$OUT"
rm -f "$OUT"/*.o "$OUT"/*.bin "$OUT"/*.s "$OUT"/driver "$OUT"/driver-split

t0=$(date +%s)
lake build ideil-native Corpus:static --wfail >/dev/null
t1=$(date +%s)
echo "== build (lake build ideil-native Corpus:static): $((t1 - t0)) s"
echo "== ideil-native"
.lake/build/bin/ideil-native "$OUT"

# oracle <name>: llvm-mc assembles $OUT/<name>.s; compare __text bytes and relocations
oracle() {
  local n="$1"
  llvm-mc -triple arm64-apple-macos -filetype=obj "$OUT/$n.s" -o "$OUT/$n.oracle.o"
  llvm-objcopy --dump-section=__TEXT,__text="$OUT/$n.ours.bin" "$OUT/$n.o" /dev/null
  llvm-objcopy --dump-section=__TEXT,__text="$OUT/$n.oracle.bin" "$OUT/$n.oracle.o" /dev/null
  local b; b=$(wc -c < "$OUT/$n.ours.bin" | tr -d ' ')
  if cmp -s "$OUT/$n.ours.bin" "$OUT/$n.oracle.bin"; then
    echo "encoding: identical to llvm-mc ($b bytes) [$n.o]"
  else
    local off lo hi
    off=$(cmp "$OUT/$n.ours.bin" "$OUT/$n.oracle.bin" | awk '{print $5}' | tr -d ,)
    off=$(( (off - 1) / 4 * 4 ))
    printf 'encoding: DIFFERENT in %s.o, first differing instruction at __text+0x%x\n' "$n" "$off"
    lo=$(( off > 16 ? off - 16 : 0 )); hi=$(( off + 20 ))
    echo "-- ours"; llvm-objdump -d --start-address=$lo --stop-address=$hi "$OUT/$n.o" | tail -n +5
    echo "-- llvm-mc"; llvm-objdump -d --start-address=$lo --stop-address=$hi "$OUT/$n.oracle.o" | tail -n +5
    exit 1
  fi
  llvm-objdump -r "$OUT/$n.o" | tail -n +3 > "$OUT/$n.reloc.ours"
  llvm-objdump -r "$OUT/$n.oracle.o" | tail -n +3 > "$OUT/$n.reloc.oracle"
  if cmp -s "$OUT/$n.reloc.ours" "$OUT/$n.reloc.oracle"; then
    echo "relocations: identical to llvm-mc ($(grep -c ARM64_RELOC_BRANCH26 "$OUT/$n.reloc.ours" || true) ARM64_RELOC_BRANCH26) [$n.o]"
  else
    echo "relocations: DIFFERENT [$n.o]"; diff "$OUT/$n.reloc.ours" "$OUT/$n.reloc.oracle" || true; exit 1
  fi
  llvm-nm -g "$OUT/$n.o" > "$OUT/$n.nm.ours"
  llvm-nm -g "$OUT/$n.oracle.o" > "$OUT/$n.nm.oracle"
  if cmp -s "$OUT/$n.nm.ours" "$OUT/$n.nm.oracle"; then
    echo "external symbols: identical to llvm-mc ($(grep -c ' T ' "$OUT/$n.nm.ours" || true) defined, $(grep -c ' U ' "$OUT/$n.nm.ours" || true) undefined) [$n.o]"
  else
    echo "external symbols: DIFFERENT [$n.o]"; diff "$OUT/$n.nm.ours" "$OUT/$n.nm.oracle" || true; exit 1
  fi
}

echo "== encoding oracle: llvm-mc -triple arm64-apple-macos"
oracle corpus

echo "== llvm-objdump parses corpus.o"
llvm-objdump --macho --private-header "$OUT/corpus.o" | tail -n +2
llvm-objdump -h "$OUT/corpus.o" | tail -n +4
nsym=$(llvm-objdump -t "$OUT/corpus.o" | grep -c ' g     F __TEXT,__text _n_')
ninsn=$(llvm-objdump -d "$OUT/corpus.o" | grep -cE '^ +[0-9a-f]+: ')
echo "symbols: $nsym global _n_* functions; disassembly: $ninsn instructions"

echo "== differential run against Lean's C backend (corpus.o)"
"$CC" -O1 -c native-test/driver.c -o "$OUT/driver.o"
"$CC" "$OUT/driver.o" "$OUT/corpus.o" .lake/build/ir/Corpus.c.o.export \
  -L "$TC/lib/lean" -lleanshared -Wl,-rpath,"$TC/lib/lean" -o "$OUT/driver" | tee "$OUT/driver.out"
"$OUT/driver" | tee "$OUT/driver.out"

echo "== split objects (roots.o + helpers.o, cross-object calls through relocations)"
oracle roots
oracle helpers
"$CC" "$OUT/driver.o" "$OUT/roots.o" "$OUT/helpers.o" .lake/build/ir/Corpus.c.o.export \
  -L "$TC/lib/lean" -lleanshared -Wl,-rpath,"$TC/lib/lean" -o "$OUT/driver-split"
"$OUT/driver-split" | tail -n 1 | sed 's/^native:/native (split link):/'
t2=$(date +%s)
echo "== total: $((t2 - t0)) s"
tail -n 1 "$OUT/driver.out"
echo "encoding: identical to llvm-mc ($(wc -c < "$OUT/corpus.ours.bin" | tr -d ' ') bytes)"
