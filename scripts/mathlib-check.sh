#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The dependency-project check with real Mathlib (macOS, or anywhere the cache host is reachable).
#
#   scripts/mathlib-check.sh [--reuse-preflight] [--no-tui] [DIR]
#
# DIR (default /tmp/ideil-mathlib-check): a Lake project that requires mathlib at tag v4.36.0.
# If DIR has no lake-manifest.json it is created (`lake update`, `lake exe cache get`, timed).
# --reuse-preflight uses /tmp/ideil-preflight-mathlib (made by scripts/preflight.sh) and only
# adds files to it (Check/*.lean, a `Check` lean_lib, `Check` in defaultTargets); it never
# deletes anything there.
#
# Then, for each engine (embedded, external), through the tests/harness CLI at 120x40:
# open Check/Basic.lean, wait for the engine label `idle` (180 s), record open-to-idle time and RSS,
# Ctrl-G with the cursor in the unsolved `by`, check the goal and that no import/unknown-identifier
# error is shown; Ctrl-B and wait for the build panel's exit line; open Check/Bad.lean, Ctrl-B,
# Ctrl-E and check the cursor lands on the error; open Check/Heavy.lean and measure again (an
# embedded run is stopped if RSS passes 8 GB). Plus the deterministic tier (`ideil-engine
# --diags/--goals/--check`). Screen dumps: .lake/mathlib-check/shots/*.txt (+ *.png).
#
# Exit 0 when the whole flow passes with the external engine (an embedded failure is reported
# but not fatal). Run from anywhere; needs `lake build ideil ideil-engine` done and npm deps of
# tests/harness installed (scripts/bootstrap.sh). Exit 2 on a bad option or a missing binary.
# Shell, not Lean: it orchestrates lake, the engine and the Node harness around a Mathlib project
# and times them, from outside the app.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # no crash dumps from test children
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # HOME is a scratch directory
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=env.sh
source "$HERE/scripts/env.sh"

DIR=/tmp/ideil-mathlib-check
REUSE=0
TUI=1
for a in "$@"; do
  case "$a" in
    --reuse-preflight) REUSE=1; DIR=/tmp/ideil-preflight-mathlib ;;
    --no-tui) TUI=0 ;;
    -h|--help) sed -n '4,26p' "$0"; exit 0 ;;
    -*) echo "mathlib-check: unknown option $a" >&2; exit 2 ;;
    *) DIR="$a" ;;
  esac
done

ideil_bin="$HERE/.lake/build/bin/ideil"
ENGINE="$HERE/.lake/build/bin/ideil-engine"
H=(node "$HERE/tests/harness/cli.mjs")
OUT="$HERE/.lake/mathlib-check/shots"
LOG="$HERE/.lake/mathlib-check"
mkdir -p "$OUT" "$LOG"
MATHLIB_REV=v4.36.0
TOOLCHAIN=leanprover/lean4:v4.36.0
RSS_LIMIT_KB=$((8 * 1024 * 1024))

# now: print the current time in seconds since the epoch, three decimals.
now() { python3 -c 'import time; print("%.3f" % time.time())'; }
# since <start>: print the seconds from <start> (a value of `now`) to now, one decimal.
since() { python3 -c "import sys; print('%.1f' % (float(sys.argv[2]) - float(sys.argv[1])))" "$1" "$(now)"; }
# say <text...>: print `== <text>` as a section line.
say() { printf '== %s\n' "$*"; }

for b in "$ideil_bin" "$ENGINE"; do
  [ -x "$b" ] || { echo "mathlib-check: $b missing; run: lake build ideil ideil-engine" >&2; exit 2; }
done

# ---------------------------------------------------------------- project
declare -a SETUP_ROWS=()
if [ ! -f "$DIR/lake-manifest.json" ]; then
  [ "$REUSE" = 1 ] && { echo "mathlib-check: $DIR has no manifest; run scripts/preflight.sh first" >&2; exit 2; }
  say "creating Lake project in $DIR (mathlib $MATHLIB_REV)"
  mkdir -p "$DIR"
  echo "$TOOLCHAIN" > "$DIR/lean-toolchain"
  cat > "$DIR/lakefile.toml" <<EOF
name = "ideilmathlibcheck"
defaultTargets = ["Check"]

[[require]]
name = "mathlib"
scope = "leanprover-community"
rev = "$MATHLIB_REV"

[[lean_lib]]
name = "Check"
globs = ["Check.+"]
EOF
  t0=$(now)
  (cd "$DIR" && "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" update 2>&1 | tail -5) || { echo "mathlib-check: lake update failed" >&2; exit 1; }
  SETUP_ROWS+=("lake update: $(since "$t0") s")
  say "lake update: $(since "$t0") s"
fi
if [ ! -f "$DIR/.lake/packages/mathlib/.lake/build/lib/lean/Mathlib/Logic/Function/Basic.olean" ] ||
   [ ${#SETUP_ROWS[@]} -gt 0 ]; then
  t0=$(now)
  (cd "$DIR" && "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" exe cache get 2>&1 | tail -5) || { echo "mathlib-check: cache get failed" >&2; exit 1; }
  SETUP_ROWS+=("lake exe cache get: $(since "$t0") s")
  say "lake exe cache get: $(since "$t0") s"
fi

# check files (rewritten every run, so the line numbers below hold)
mkdir -p "$DIR/Check"
cat > "$DIR/Check/Basic.lean" <<'EOF'
import Mathlib.Logic.Function.Basic
import Mathlib.Order.Basic

open Function

theorem check_comp_inj {α β γ : Type*} {f : β → γ} {g : α → β}
    (hf : Injective f) (hg : Injective g) : Injective (f ∘ g) :=
  hf.comp hg

example {α : Type*} [PartialOrder α] (a b : α) (h₁ : a ≤ b) (h₂ : b ≤ a) : a = b := by
  sorry

#check @le_antisymm
EOF
cat > "$DIR/Check/Heavy.lean" <<'EOF'
import Mathlib.Analysis.SpecialFunctions.Pow.Real

theorem check_rpow_one (x : ℝ) : x ^ (1 : ℝ) = x := Real.rpow_one x

example (x : ℝ) (hx : 0 < x) : 0 < x ^ (2 : ℝ) := by
  sorry
EOF
cat > "$DIR/Check/Bad.lean" <<'EOF'
import Mathlib.Logic.Function.Basic

theorem check_bad (p : Prop) (hp : p) : p := by
  exact not_a_mathlib_lemma hp
EOF
# register the lib (append-only edits; the preflight lakefile keeps its own lib)
LF="$DIR/lakefile.toml"
if ! grep -q '^name = "Check"' "$LF"; then
  printf '\n[[lean_lib]]\nname = "Check"\nglobs = ["Check.+"]\n' >> "$LF"
fi
if grep -q '^defaultTargets' "$LF" && ! grep -q '^defaultTargets.*"Check"' "$LF"; then
  sed -i.bak -E 's/^(defaultTargets = \[.*)\]$/\1, "Check"]/' "$LF" && rm -f "$LF.bak"
fi
GOAL_LINE=11; GOAL_COL=3     # inside `by` of the example in Basic.lean
HEAVY_LINE=6                 # `sorry` line in Heavy.lean
BAD_LINE=4; BAD_COL=9        # `not_a_mathlib_lemma`
say "project: $DIR ($(cat "$DIR/lean-toolchain"))"

# ---------------------------------------------------------------- deterministic tier
declare -a DET_ROWS=()
BAD_RE='Unknown identifier|unknown identifier|unknown module|unknown package|object file .* does not exist|could not resolve import'
det() {  # det <label> <expect-regex> <args...>
  local label=$1 want=$2; shift 2
  local f="$LOG/det-${label// /_}.txt" t0 rc ok
  t0=$(now)
  (cd "$DIR" && /usr/bin/time -l "$ENGINE" "$@") >"$f" 2>&1; rc=$?
  local secs; secs=$(since "$t0")
  local rss; rss=$(awk '/maximum resident set size/ {printf "%d", $1/1048576}' "$f")
  ok=PASS
  grep -Eq -- "$want" "$f" || ok=FAIL
  if grep -Eq "$BAD_RE" "$f"; then ok=FAIL; fi
  DET_ROWS+=("$(printf '%-34s %-4s rc=%-2s %6s s %6s MB' "$label" "$ok" "$rc" "$secs" "$rss")")
  echo "   $label: $ok rc=$rc ${secs}s ${rss}MB"
  grep -v -E '^ +[0-9]+  [a-z]' "$f" | sed 's/^/     | /' | head -12
}
say "deterministic tier (ideil-engine)"
for e in embedded external; do
  det "$e --diags Basic" 'idle=true' --engine "$e" --verbose --diags Check/Basic.lean
  det "$e --goals $GOAL_LINE:$GOAL_COL Basic" '⊢ a = b' --engine "$e" --goals "$GOAL_LINE:$GOAL_COL" Check/Basic.lean
  det "$e --diags Heavy" 'idle=true' --engine "$e" --verbose --diags Check/Heavy.lean
done
det "--check Basic (con-leche)" 'con-leche: (accepted|declined)' --check Check/Basic.lean
CHECK_RESULT=$(grep -Eo 'con-leche: [a-z]+ [^(]*\([0-9]+ ms' "$LOG/det---check_Basic_(con-leche).txt" | head -1)

# ---------------------------------------------------------------- TUI flow
declare -a TUI_ROWS=()
EXT_OK=1
EMB_OK=1
fail() {  # fail <engine> <what>
  echo "   FAIL ($1): $2"
  if [ "$1" = external ]; then EXT_OK=0; else EMB_OK=0; fi
}
dump() {  # dump <name>: text + png
  "${H[@]}" text --plain > "$OUT/$1.txt" 2>&1
  local png; png=$("${H[@]}" shot "$1" 2>/dev/null | tail -1)
  [ -f "$png" ] && cp "$png" "$OUT/$1.png"
}
rss_mb() {  # app + children (lean --server / --worker), MB
  "${H[@]}" proc | python3 -c '
import json, sys
j = json.load(sys.stdin)
def tot(p):
    return (p.get("rssKb") or 0) + sum(tot(c) for c in p.get("children") or [])
print(tot(j) // 1024)'
}
# open <engine> <file> -> sets OPEN_S, RSS_MB, PEAK_MB, OPEN_OK (0/1); stops embedded at 8 GB
open_file() {
  local e=$1 file=$2 t0 r
  OPEN_OK=0; PEAK_MB=0; RSS_MB=0
  t0=$(now)
  "${H[@]}" start --cols 120 --rows 40 --env "IDEIL_ENGINE=$e" -- "$ideil_bin" "$DIR/$file" >/dev/null || return
  "${H[@]}" expect --timeout 20000 "IDEiL  " >/dev/null || return
  local deadline; deadline=$(python3 -c "print(int($(now)) + 180)")
  while [ "$(python3 -c 'import time; print(int(time.time()))')" -lt "$deadline" ]; do
    if "${H[@]}" expect --timeout 500 "$e idle" >/dev/null 2>&1; then OPEN_OK=1; break; fi
    r=$(rss_mb); [ "$r" -gt "$PEAK_MB" ] && PEAK_MB=$r
    if [ $((r * 1024)) -gt $RSS_LIMIT_KB ]; then echo "   RSS ${r} MB > 8 GB: stopping"; OPEN_OK=2; break; fi
  done
  OPEN_S=$(since "$t0")
  RSS_MB=$(rss_mb); [ "$RSS_MB" -gt "$PEAK_MB" ] && PEAK_MB=$RSS_MB
}
# no_import_error <name>: succeed when the captured screen $OUT/<name>.txt shows no import or
# unknown-identifier error (matches of $BAD_RE).
no_import_error() { ! grep -Eq "$BAD_RE" "$OUT/$1.txt"; }

if [ "$TUI" = 1 ]; then
  for e in embedded external; do
    say "TUI: $e"
    # --- Basic: open, goals
    open_file "$e" Check/Basic.lean
    goals=no; build="-"; bad="-"; heavy_s="-"; heavy_rss="-"; heavy_goals="-"
    if [ "$OPEN_OK" = 1 ]; then
      basic_s=$OPEN_S; basic_rss=$RSS_MB
      "${H[@]}" key F9 >/dev/null
      "${H[@]}" tokens "$(printf '<Down>%.0s' $(seq 2 $GOAL_LINE))<Home>" >/dev/null
      if "${H[@]}" expect "Ln $GOAL_LINE, Col $GOAL_COL " >/dev/null &&
         "${H[@]}" expect --timeout 30000 "⊢ a = b" >/dev/null; then goals=yes; fi
      dump "${e}_basic_goals"
      no_import_error "${e}_basic_goals" || { goals="no (import error)"; }
      [ "$goals" = yes ] || fail "$e" "Basic.lean goals"
      # --- Ctrl-B
      t0=$(now)
      "${H[@]}" key F7 >/dev/null
      if "${H[@]}" expect --timeout 900000 "Build: exit [0-9]+ in" >/dev/null; then
        dump "${e}_basic_build"
        build=$(grep -Eo 'Build: exit [0-9]+ in [0-9.]+ s, [0-9]+ errors?' "$OUT/${e}_basic_build.txt" | head -1)
        echo "   $build (wall $(since "$t0") s)"
        # the panel shows the tail of the output, so the error line itself may have scrolled
        # out; the header's error count is what the panel parsed
        case "$build" in *", 1 error"*) ;; *) fail "$e" "build header does not report the Bad.lean error" ;; esac
      else
        dump "${e}_basic_build"; build="no exit line"; fail "$e" "build did not finish"
      fi
    else
      basic_s="${OPEN_S}(timeout)"; basic_rss=$RSS_MB
      dump "${e}_basic_open_timeout"; fail "$e" "Basic.lean did not reach idle"
    fi
    # --- Bad: Ctrl-B, Ctrl-E
    open_file "$e" Check/Bad.lean
    if [ "$OPEN_OK" = 1 ]; then
      "${H[@]}" key F7 >/dev/null
      if "${H[@]}" expect --timeout 900000 "Build: exit [0-9]+ in" >/dev/null; then
        "${H[@]}" key C-Home >/dev/null; "${H[@]}" expect "Ln 1, Col 1 " >/dev/null
        "${H[@]}" key C-e >/dev/null
        if "${H[@]}" expect "Ln $BAD_LINE, Col $BAD_COL " >/dev/null; then bad="cursor on $BAD_LINE:$BAD_COL"
        else bad="cursor not on error"; fail "$e" "Ctrl-E did not land on the error"; fi
        dump "${e}_bad_ctrl_e"
      else
        bad="no exit line"; dump "${e}_bad_ctrl_e"; fail "$e" "Bad.lean build did not finish"
      fi
    else
      bad="open timeout"; dump "${e}_bad_open_timeout"; fail "$e" "Bad.lean did not reach idle"
    fi
    # --- Heavy: open, goals
    open_file "$e" Check/Heavy.lean
    heavy_s=$OPEN_S; heavy_rss=$PEAK_MB
    if [ "$OPEN_OK" = 1 ]; then
      "${H[@]}" key F9 >/dev/null
      "${H[@]}" tokens "$(printf '<Down>%.0s' $(seq 2 $HEAVY_LINE))<Home>" >/dev/null
      if "${H[@]}" expect --timeout 30000 "⊢ 0 < x \\^ 2" >/dev/null; then heavy_goals=yes; else heavy_goals=no; fi
      dump "${e}_heavy_goals"
      no_import_error "${e}_heavy_goals" || heavy_goals="no (import error)"
      [ "$heavy_goals" = yes ] || fail "$e" "Heavy.lean goals"
    elif [ "$OPEN_OK" = 2 ]; then
      heavy_s="${OPEN_S}(stopped)"; heavy_goals="stopped >8 GB"; dump "${e}_heavy_rss_stop"; fail "$e" "Heavy.lean RSS > 8 GB"
    else
      heavy_s="${OPEN_S}(timeout)"; heavy_goals=no; dump "${e}_heavy_open_timeout"; fail "$e" "Heavy.lean did not reach idle"
    fi
    "${H[@]}" stop >/dev/null 2>&1
    TUI_ROWS+=("$(printf '%-8s | Basic %6s s %6s MB goals=%-3s | %-34s | Bad: %-16s | Heavy %6s s %6s MB goals=%s' \
      "$e" "$basic_s" "$basic_rss" "$goals" "$build" "$bad" "$heavy_s" "$heavy_rss" "$heavy_goals")")
  done
fi

# ---------------------------------------------------------------- summary
echo
echo "================ mathlib-check summary ================"
echo "project   $DIR  (mathlib $MATHLIB_REV, $(cat "$DIR/lean-toolchain"))"
echo "machine   $(sysctl -n machdep.cpu.brand_string 2>/dev/null || uname -m), $(( $(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1073741824 )) GB, $(uname -sr)"
for r in "${SETUP_ROWS[@]+"${SETUP_ROWS[@]}"}"; do echo "setup     $r"; done
echo "-- deterministic tier (ideil-engine; wall s, max RSS MB)"
for r in "${DET_ROWS[@]}"; do echo "  $r"; done
echo "  check: ${CHECK_RESULT:-none}"
if [ "$TUI" = 1 ]; then
  echo "-- TUI (harness 120x40; open-to-idle s, RSS MB app+children)"
  for r in "${TUI_ROWS[@]}"; do echo "  $r"; done
  echo "-- evidence: $OUT/{embedded,external}_{basic_goals,basic_build,bad_ctrl_e,heavy_goals}.txt"
  echo "embedded: $([ $EMB_OK = 1 ] && echo PASS || echo FAIL)   external: $([ $EXT_OK = 1 ] && echo PASS || echo FAIL)"
fi
DET_FAIL=0
for r in "${DET_ROWS[@]}"; do case "$r" in *" FAIL "*) case "$r" in external*|--check*) DET_FAIL=1 ;; esac ;; esac; done
if [ "$EXT_OK" = 1 ] && [ "$DET_FAIL" = 0 ]; then echo "MATHLIB CHECK PASS"; exit 0; fi
echo "MATHLIB CHECK FAIL"; exit 1
