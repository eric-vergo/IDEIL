#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The release's comparison of PILean's audit of the figures, and the folders that the audit reads,
# on planted faults (docs/design/release-figure-audit.md, "What phase A can and cannot do"):
# `scripts/release-data.py figures` and `audit-libs`, run as a release runs them
# (`/usr/bin/python3 -I -S`), on the honest fixture tests/fixtures/release-figures and on one copy
# of it for each plant.
#   bash tests/build/release_figures.sh
# 1. The pinned state. The script as it is takes no output as an audit's result: its AUDIT_LAYOUT
#    is None, because the audit of the pinned PILean names no layout of figure records. The honest
#    fixture, and the same output in the pinned audit's form, each end with status 3 and the line
#    that says so.
# 2. The one value. A copy of the script whose line `AUDIT_LAYOUT = None` reads `AUDIT_LAYOUT = 2`
#    (no other line differs) is the comparison as it is after the move of the PILean pin; every
#    case below runs that copy.
# 3. The honest fixture passes with its three lines, the line "not looked at" among them, and no
#    line of any case says proved, verified or checked.
# 4. Each plant of `figures` ends with its status and its exact line: 1 for a figure that failed
#    (a forged label on a page, an extra figure, a wrong record, a wrong manifest, an axiom outside
#    the three), 3 for an audit that did not run to a result the release takes (no first line, no
#    layout, another identity, a refusal, no summary, wrong counts, a second line of a figure) or a
#    result that cannot be compared (a missing or empty record, a link in the site).
# 5. The forms of a label that the comparison does not read: a page that draws a label without the
#    renderer's classes passes. The case states that limit; it is not a check that holds a release.
# 6. `audit-libs` puts the honest folders together, and refuses a symbolic link, a file with two
#    names, a changed sealed file, a name outside the allowed set, a module of Lean's or PILean's
#    library and a module in two folders; a file of phase A that the sealed build also made is not
#    used and is counted.
# Exit status: 0 when every case gave its status and its line, 1 otherwise (each failed case is
# named). It writes only a scratch folder in TMPDIR, removed at the end.
# Shell, not Lean: it runs the release's trusted Python script on planted files.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
fx="$root/tests/fixtures/release-figures"
T="$(mktemp -d "${TMPDIR:-/tmp}"/ideil-release-figures.XXXXXX)" || exit 2
trap 'rm -rf "$T"' EXIT
bad=0; cases=0
ident="$(printf 'ab%.0s' $(seq 32))"
: >"$T/empty"

# rd SCRIPT ARGS...: the trusted script SCRIPT as a release runs it
rd() { local s="$1"; shift; /usr/bin/python3 -I -S "$s" "$@"; }

# figures_in DIR [STATUS [IDENTITY [STDERR]]]: `figures` of the copy with the pinned layout on the
# case folder DIR, for the audit's exit status STATUS (default 0); prints its lines and `status N`
figures_in() {
  rd "$T/rd/release-data.py" figures "$1/audit.txt" --exit "${2:-0}" --stderr "${4:-$T/empty}" \
    --identity "${3:-$ident}" --record "$1/figure-audit.txt" --statements "$1/figure-statements.txt" --site "$1/site"
  echo "status $?"
}

# fresh NAME: a new copy of the honest fixture for the case NAME; prints its folder
fresh() { rm -rf "${T:?}/$1"; cp -R "$fx" "$T/$1"; printf '%s\n' "$T/$1"; }

# want NAME STATUS LINE OUTPUT: the case NAME passes when OUTPUT ends with `status STATUS`, holds
# the exact line LINE, and has no line with the words proved, verified or checked (but in the name
# of the chapter Figures of Proved Statements)
want() {
  cases=$((cases + 1))
  if [ "$(printf '%s\n' "$4" | tail -n 1)" = "status $2" ] && printf '%s\n' "$4" | grep -qxF -- "$3" \
      && ! printf '%s\n' "$4" | sed 's/Figures.of.Proved.Statements//g' | grep -qiE 'proved|verified|checked'; then echo "  ok   $1"
  else echo "  FAIL $1 (wanted status $2 and the line: $3)"; printf '%s\n' "$4" | cut -c1-600 | sed 's/^/       | /'; bad=1; fi
}

# summary_with DIR SED-EXPRESSION: rewrites the summary line of DIR's audit output
summary_with() { sed -i '' -e "/^summary: /$2" "$1/audit.txt"; }

not_run="figures: the audit did not run; this build says nothing about the figures"
no_compare="figures: the audit's result could not be compared; this build says nothing about the figures"
one="figures: the audit does not give 1 figure the label that this build shows"

echo "== the pinned state: no output is an audit's result"
[ "$(grep -c '^AUDIT_LAYOUT = ' scripts/release-data.py)" = 1 ] && grep -qx 'AUDIT_LAYOUT = None' scripts/release-data.py \
  || { echo "  FAIL scripts/release-data.py does not hold the one line AUDIT_LAYOUT = None"; bad=1; }
d="$(fresh pinned)"
out="$(rd scripts/release-data.py figures "$d/audit.txt" --exit 0 --stderr "$T/empty" --identity "$ident" \
  --record "$d/figure-audit.txt" --statements "$d/figure-statements.txt" --site "$d/site"; echo "status $?")"
want "the script as it is: the honest fixture is no audit's result" 3 "$not_run" "$out"
printf '%s\n' "$out" | grep -q '^figures: FAIL: this revision pins no layout of the audit.s figure records (AUDIT_LAYOUT of scripts/release-data.py)' \
  || { echo "  FAIL the pinned state does not say that no layout is pinned"; bad=1; }

echo "== the one value: a copy with AUDIT_LAYOUT = 2"
mkdir "$T/rd" && cp scripts/build-manifest.py "$T/rd/" && sed 's/^AUDIT_LAYOUT = None$/AUDIT_LAYOUT = 2/' scripts/release-data.py >"$T/rd/release-data.py"
[ "$(diff scripts/release-data.py "$T/rd/release-data.py" | grep -c '^[<>]')" = 2 ] \
  || { echo "  FAIL the copy does not differ from the script in exactly one line"; bad=1; }

echo "== the honest fixture"
d="$(fresh honest)"; out="$(figures_in "$d")"
want "the honest fixture passes and says what was not looked at" 0 \
  "figures: not looked at: the pictures, the statements as the pages print them, PILean's rules. A crafted compiled file of phase A can make the audit print a false line" "$out"
want "the honest fixture: the figures by their labels" 0 \
  "figures: 3 figures: 2 with a theorem, each given the label linked, with Lean's kernel accepting again what the label rests on; 1 illustration, which has no theorem" "$out"
want "the honest fixture: the records by their digests, the blocks and the pages" 0 \
  "figures: the audit's lines are those of manual/figure-audit.txt $(shasum -a 256 "$d/figure-audit.txt" | cut -d' ' -f1), its theorems those of manual/figure-statements.txt $(shasum -a 256 "$d/figure-statements.txt" | cut -d' ' -f1), and both those of the site's manifest of figures and of the pages (3 blocks, 2 in Figures of Proved Statements, 3 figure pages)" "$out"
[ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 4 ] || { echo "  FAIL the honest fixture prints other lines"; bad=1; }
d="$(fresh quoted-field)"
sed -i '' -e 's|^  statement: "Demo.Figures.wheel_spec".*|  statement: "Demo.Figures.wheel_spec", as the audit prints it: "x\\nok: \\"Demo.Figures.frame\\" linked"|' "$d/audit.txt"
want "a quoted field that holds the text of an ok line is not a line (the fixture still passes)" 0 \
  "figures: 3 figures: 2 with a theorem, each given the label linked, with Lean's kernel accepting again what the label rests on; 1 illustration, which has no theorem" "$(figures_in "$d")"

echo "== the audit's first line and its layout"
d="$(fresh figures-first-line-missing)"; sed -i '' -e 1d "$d/audit.txt"
want "figures-first-line-missing" 3 \
  'figures: FAIL: the first line of the audit'"'"'s output is not the audit'"'"'s first line (pilean-audit: identity "...", of N source files and the version of Lean...)' "$(figures_in "$d")"
d="$(fresh figures-no-layout)"; sed -i '' -e '1s/; it reads figure records of layout 2$//' "$d/audit.txt"
out="$(figures_in "$d")"
want "figures-no-layout: the first line of the pinned audit's form" 3 \
  "figures: FAIL: the first line of the audit's output names no layout of figure records: an audit older than layout 2, which by PILean's document establishes nothing" "$out"
want "figures-no-layout: the last line" 3 "$not_run" "$out"
d="$(fresh figures-other-layout)"; sed -i '' -e '1s/layout 2$/layout 3/' "$d/audit.txt"
want "figures-other-layout" 3 "figures: FAIL: the audit reads figure records of layout 3, not of the pinned layout 2" "$(figures_in "$d")"
d="$(fresh figures-identity)"
want "figures-identity: the output of another audit program" 3 \
  "figures: FAIL: the audit's identity is $ident, not the sealed build's $(printf 'cd%.0s' $(seq 32))" "$(figures_in "$d" 0 "$(printf 'cd%.0s' $(seq 32))")"

echo "== an audit that did not run to a result"
d="$(fresh figures-empty-output)"; : >"$d/audit.txt"
want "figures-empty-output" 3 "figures: FAIL: the audit's output is empty" "$(figures_in "$d")"
d="$(fresh figures-output-missing)"; rm "$d/audit.txt"
want "figures-output-missing" 3 "figures: FAIL: the audit's output cannot be read (No such file or directory)" "$(figures_in "$d")"
d="$(fresh figures-no-summary)"; sed -i '' -e '$d' "$d/audit.txt"
want "figures-no-summary" 3 \
  "figures: FAIL: PILean's audit did not run to its summary (exit 0): the last line is self-check: this run is a self-check: it establishes nothing for a reader" "$(figures_in "$d")"
d="$(fresh figures-bytes-after)"; printf 'ok: "Demo.Figures.frame" linked' >>"$d/audit.txt"
want "figures-bytes-after: bytes after the last line feed" 3 "figures: FAIL: the audit's output has bytes after its last line feed" "$(figures_in "$d")"
d="$(fresh figures-unknown-line)"; sed -i '' -e '3s/^/label: /' "$d/audit.txt"
want "figures-unknown-line: a line with a tag that the audit does not have" 3 \
  "figures: FAIL: line 3 of the audit's output is not a line of the audit's grammar: 'label: lean: \"Lean 4.36.0, commit 0000000000000000000000000000000000000000\", lib'" "$(figures_in "$d")"
d="$(fresh figures-summary-twice)"; sed -i '' -n -e '/^summary: /p' -e p "$d/audit.txt"
want "figures-summary-twice: two summary lines" 3 \
  "figures: FAIL: the audit's output has two lines summary" "$(figures_in "$d")"
d="$(fresh figures-summary-counts)"; summary_with "$d" 's/ established=2 / established=3 /'
want "figures-summary-counts" 3 "figures: FAIL: the summary of the audit's output does not count the lines above it (established)" "$(figures_in "$d")"
d="$(fresh figures-stderr)"; printf 'dyld: Library not loaded\n' >"$T/err"
want "figures-stderr: bytes on the standard error" 3 "figures: FAIL: the audit wrote 25 bytes to its standard error" "$(figures_in "$d" 0 "$ident" "$T/err")"
d="$(fresh figures-exit-status)"
want "figures-exit-status: the program's status is not the summary's" 3 "figures: FAIL: the audit's program ended with 1 and its summary says exit=0" "$(figures_in "$d" 1)"
want "figures-exit-signal: a program ended by a signal" 3 "figures: FAIL: PILean's audit did not run to its summary (exit 134)" "$(figures_in "$d" 134)"
d="$(fresh figures-refused)"
{ sed -n 1,2p "$fx/audit.txt"; echo 'refused: the audit took more than 1 seconds (--wall); its confined process was stopped. Nothing is established'
  echo 'self-check: this run is a self-check: it establishes nothing for a reader'
  echo 'summary: figures=0 ok=0 established=0 not-established=0 differences=0 not-registered=0 not-listed=0 refused-links=0 not-classified=0 refusals=1 subset=no self-check=yes exit=2'; } >"$d/audit.txt"
out="$(figures_in "$d" 2)"
want "figures-refused: the audit's own refusal, as it printed it" 3 \
  "figures: FAIL: PILean's audit did not run to its summary (exit 2): refused: the audit took more than 1 seconds (--wall); its confined process was stopped. Nothing is established" "$out"
want "figures-refused: the last line" 3 "$not_run" "$out"
d="$(fresh figures-unconfined)"; sed -i '' -e 's/^confined: .*/unconfined: this run reads the .olean files in this process, without a sandbox./' "$d/audit.txt"
want "figures-unconfined" 3 "figures: FAIL: the audit's run was not confined (its lines confined and unconfined)" "$(figures_in "$d")"
d="$(fresh figures-no-probes)"; sed -i '' -e '/^probes: /d' "$d/audit.txt"
want "figures-no-probes: no line of what the sandbox denied" 3 \
  "figures: FAIL: the audit's output does not have one line probes (what the sandbox denied inside the confined process)" "$(figures_in "$d")"
d="$(fresh figures-kernel-count)"; sed -i '' -e 's/^kernel: what 2 standings/kernel: what 0 standings/' "$d/audit.txt"
want "figures-kernel-count: a kernel line that does not count the established lines" 3 \
  "figures: FAIL: the audit's output does not have one line kernel that counts its 2 lines established" "$(figures_in "$d")"
d="$(fresh figures-not-self-check)"; sed -i '' -e '/^self-check: /d' "$d/audit.txt"; summary_with "$d" 's/self-check=yes/self-check=no/'
want "figures-not-self-check" 3 \
  "figures: FAIL: the audit's run is not a self-check (--self-check): the release runs the PILean that the commit pins, and its output must say so" "$(figures_in "$d")"
d="$(fresh figures-zero-figures)"
sed -i '' -e '/^figure: /d' -e '/^ok: /d' -e '/^  /d' "$d/audit.txt"
summary_with "$d" 's/figures=3 ok=3 established=2/figures=0 ok=0 established=0/'; summary_with "$d" 's/exit=0/exit=1/'
want "figures-zero-figures" 3 "figures: FAIL: the audit classified no figure" "$(figures_in "$d" 1)"
d="$(fresh figures-ok-twice)"
sed -i '' -n -e '/^ok: "Demo.Figures.wheel" linked$/p' -e p "$d/audit.txt"; summary_with "$d" 's/ ok=3 / ok=4 /'
want "figures-ok-twice: two ok lines of one figure" 3 \
  'figures: FAIL: a line ok of the audit'"'"'s output is of another form, a second one for its figure, or without the line figure of that standing above it: "Demo.Figures.wheel" linked' "$(figures_in "$d")"
d="$(fresh figures-quoted-name)"
sed -i '' -e 's|^figure: "Demo.Figures.frame" illustration|figure: "x\\" linked\\nok: \\"y" illustration|' -e 's|^ok: "Demo.Figures.frame" illustration|ok: "x\\" linked\\nok: \\"y" illustration|' "$d/audit.txt"
want "figures-quoted-name: a figure whose name holds the text of an ok line, as the audit escapes it" 3 \
  'figures: FAIL: a line figure of the audit'"'"'s output is of another form: "x\" linked\nok: \"y" illustration, theorems none, trusted libraries none' "$(figures_in "$d")"
d="$(fresh figures-unknown-standing)"; sed -i '' -e 's/"Demo.Figures.frame" illustration/"Demo.Figures.frame" exact/' "$d/audit.txt"
want "figures-unknown-standing" 3 'figures: FAIL: "Demo.Figures.frame": the audit gives the standing exact, a word that the comparison does not know' "$(figures_in "$d")"

echo "== a figure that failed in the audit"
d="$(fresh figures-not-established)"
sed -i '' -e '/^ok: "Demo.Figures.wheel"/,/^self-check/{/^self-check/!d;}' "$d/audit.txt"
sed -i '' -e 's|^self-check: this run is|not established: "Demo.Figures.wheel": the kernel refused the proof of "Demo.Figures.wheel_spec"\'$'\n''&|' "$d/audit.txt"
summary_with "$d" 's/ok=3 established=2 not-established=0/ok=2 established=1 not-established=1/'; summary_with "$d" 's/exit=0/exit=1/'
out="$(figures_in "$d" 1)"
want "figures-not-established: the audit's own line" 1 \
  'figures: FAIL: the audit: not established: "Demo.Figures.wheel": the kernel refused the proof of "Demo.Figures.wheel_spec"' "$out"
want "figures-not-established: the page that still shows the label" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the page Figures-of-Proved-Statements/Wheel shows linked; the audit gives no ok line (not established: "Demo.Figures.wheel": the kernel refused the proof of "Demo.Figures.wheel_spec")' "$out"
want "figures-not-established: the last line" 1 "$one" "$out"
d="$(fresh figures-extra-axiom)"; sed -i '' -e 's/^  axioms: "Demo.Figures.wheel_spec": .*/  axioms: "Demo.Figures.wheel_spec": "propext", "Demo.assumed"/' "$d/audit.txt"
want "figures-extra-axiom" 1 'figures: FAIL: "Demo.Figures.wheel": its theorem "Demo.Figures.wheel_spec" rests on the axiom Demo.assumed' "$(figures_in "$d")"
d="$(fresh figures-fewer-modules)"
sed -i '' -e '/^figure: "Demo.Figures.split"/,/^self-check/{/^self-check/!d;}' "$d/audit.txt"
sed -i '' -e 's|^self-check: this run is|not registered: the manifest lists "Demo.Figures.split" ("Demo/Figures/Demo.Figures.split.svg"), which the build does not register\'$'\n''not registered: the manifest lists "Demo.Figures.wheel" ("Demo/Figures/Demo.Figures.wheel.svg"), which the build does not register\'$'\n''&|' "$d/audit.txt"
summary_with "$d" 's/figures=3 ok=3 established=2 not-established=0 differences=0 not-registered=0/figures=1 ok=1 established=0 not-established=0 differences=0 not-registered=2/'; summary_with "$d" 's/exit=0/exit=1/'
out="$(figures_in "$d" 1)"
want "figures-fewer-modules: a figure of the manifest that the audited modules do not hold" 1 \
  'figures: FAIL: "Demo.Figures.split": the audit gives no ok line (not registered: the manifest lists "Demo.Figures.split" ("Demo/Figures/Demo.Figures.split.svg"), which the build does not register); the record manual/figure-audit.txt has linked' "$out"
want "figures-fewer-modules: the last line" 1 "figures: the audit does not give 2 figures the label that this build shows" "$out"

echo "== the commit's records"
d="$(fresh figures-record-label)"; sed -i '' -e 's/^ok: "Demo.Figures.frame" illustration$/ok: "Demo.Figures.frame" linked/' "$d/figure-audit.txt"
out="$(figures_in "$d")"
want "figures-record-label: a record with another label" 1 \
  'figures: FAIL: "Demo.Figures.frame": the audit gives illustration; the record manual/figure-audit.txt has linked' "$out"
want "figures-record-label: the last line" 1 "$one" "$out"
d="$(fresh figures-record-missing)"; sed -i '' -e '/Demo.Figures.wheel/d' "$d/figure-audit.txt"
want "figures-record-missing: a record without a figure" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the audit gives linked; the record manual/figure-audit.txt has no line' "$(figures_in "$d")"
d="$(fresh figures-record-extra)"; echo 'ok: "Demo.Figures.eighth" linked' >>"$d/figure-audit.txt"
want "figures-record-extra: a record with one more figure" 1 \
  'figures: FAIL: "Demo.Figures.eighth": the audit gives no ok line; the record manual/figure-audit.txt has linked' "$(figures_in "$d")"
d="$(fresh figures-record-twice)"; echo 'ok: "Demo.Figures.wheel" illustration' >>"$d/figure-audit.txt"
out="$(figures_in "$d")"
want "figures-record-twice: two lines of one figure" 3 \
  'figures: FAIL: the record manual/figure-audit.txt: line 5 is not `ok: "<figure>" <standing>`, or is a second line of its figure' "$out"
want "figures-record-twice: the last line" 3 "$no_compare" "$out"
d="$(fresh figures-record-empty)"; echo '# no line' >"$d/figure-audit.txt"
want "figures-record-empty" 3 "figures: FAIL: the record manual/figure-audit.txt records no figure" "$(figures_in "$d")"
d="$(fresh figures-record-none)"; rm "$d/figure-audit.txt"
want "figures-record-none: no record" 3 "figures: FAIL: the record manual/figure-audit.txt cannot be read (No such file or directory)" "$(figures_in "$d")"
d="$(fresh figures-statements-theorem)"; sed -i '' -e 's/^theorem Demo.Figures.wheel_spec /theorem Demo.Figures.wheel_other /' "$d/figure-statements.txt"
want "figures-statements-theorem: the record of statements names another theorem" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the audit gives the theorems "Demo.Figures.wheel_spec"; the record manual/figure-statements.txt has "Demo.Figures.wheel_other"' "$(figures_in "$d")"
d="$(fresh figures-statements-missing)"; sed -i '' -e '/^figure Demo.Figures.split$/,/^pin /d' "$d/figure-statements.txt"
want "figures-statements-missing: a linked figure without its record of statements" 1 \
  'figures: FAIL: "Demo.Figures.split": the audit gives the theorems "Demo.Figures.split_spec"; the record manual/figure-statements.txt has none' "$(figures_in "$d")"

echo "== the site's manifest of figures"
man=site/-verso-data/pilean-figures/manifest.json
d="$(fresh figures-manifest-standing)"; sed -i '' -e 's/"standing": "illustration"/"standing": "linked"/' "$d/$man"
want "figures-manifest-standing: a manifest with another standing" 1 \
  'figures: FAIL: "Demo.Figures.frame": the audit gives illustration with the theorems none; the site'"'"'s manifest of figures has "linked" with the theorems none' "$(figures_in "$d")"
d="$(fresh figures-manifest-extra)"
sed -i '' -e 's|^ "files": \[$| "files": [ {"path": "e.svg", "module": "Demo.Figures", "decl": "Demo.Figures.eighth", "standing": "linked", "theorems": ["Demo.Figures.eighth_spec"]},|' "$d/$man"
want "figures-manifest-extra: a figure of the manifest that the audit does not give" 1 \
  'figures: FAIL: "Demo.Figures.eighth": the audit gives no ok line; the site'"'"'s manifest of figures has "linked" with the theorems "Demo.Figures.eighth_spec"' "$(figures_in "$d")"
d="$(fresh figures-manifest-empty)"; echo '{"format": "pilean-manifest-8", "files": []}' >"$d/$man"
want "figures-manifest-empty" 3 "figures: FAIL: the site's manifest of figures lists no file" "$(figures_in "$d")"
d="$(fresh figures-manifest-none)"; rm "$d/$man"
want "figures-manifest-none: no manifest" 3 "figures: FAIL: the site's manifest of figures cannot be read (No such file or directory)" "$(figures_in "$d")"

echo "== the pages"
key='<span class="pilean-source-item"><span class="pilean-source-key pilean-source-linked">Linked theorem, an unconditional equation of the figure</span><code class="pilean-decl">Demo.Figures.frame_spec</code></span>'
d="$(fresh figures-page-label)"; sed -i '' -e "s|<span class=\"pilean-source-item\"><span class=\"pilean-source-key\">Page</span>|$key&|" "$d/site/Guide/index.html"
out="$(figures_in "$d")"
want "figures-page-label: an illustration shown as linked" 1 \
  'figures: FAIL: "Demo.Figures.frame": the page Guide shows linked; the audit gives illustration' "$out"
want "figures-page-label: the last line" 1 "$one" "$out"
d="$(fresh figures-page-eighth)"
sed "s|<span class=\"pilean-source-item\"><span class=\"pilean-source-key\">Page</span>|$key&|" "$d/site/Guide/index.html" >"$T/eighth.html"
mkdir "$d/site/Figures-of-Proved-Statements/Frame" && mv "$T/eighth.html" "$d/site/Figures-of-Proved-Statements/Frame/index.html"
sed -i '' -e 's/All two pictures/All three pictures/' "$d/site/Figures-of-Proved-Statements/index.html"
want "figures-page-eighth: one more figure in the chapter of proved statements, its sentence changed too" 1 \
  'figures: FAIL: "Demo.Figures.frame": the page Figures-of-Proved-Statements/Frame shows linked; the audit gives illustration' "$(figures_in "$d")"
d="$(fresh figures-page-twice)"; mkdir "$d/site/Figures-of-Proved-Statements/Again"
cp "$d/site/Figures-of-Proved-Statements/Wheel/index.html" "$d/site/Figures-of-Proved-Statements/Again/index.html"
sed -i '' -e 's/All two pictures/All three pictures/' "$d/site/Figures-of-Proved-Statements/index.html"
want "figures-page-twice: one linked figure shown twice in the chapter" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the chapter Figures of Proved Statements shows the figure twice' "$(figures_in "$d")"
d="$(fresh figures-page-number)"; sed -i '' -e 's/All two pictures/All seven pictures/' "$d/site/Figures-of-Proved-Statements/index.html"
want "figures-page-number: the chapter's sentence gives another number" 1 \
  'figures: FAIL: the chapter Figures of Proved Statements shows 2 figures and says "All seven pictures of this chapter"' "$(figures_in "$d")"
d="$(fresh figures-page-unlabelled)"; cp "$d/site/Guide/index.html" "$d/site/Figures-of-Proved-Statements/Split/index.html"
want "figures-page-unlabelled: a figure without a theorem in the chapter" 1 \
  'figures: FAIL: "Demo.Figures.frame": the page Figures-of-Proved-Statements/Split shows the figure in the chapter Figures of Proved Statements without a linked theorem' "$(figures_in "$d")"
d="$(fresh figures-page-unknown)"; sed -i '' -e 's/<code class="pilean-decl">Demo.Figures.frame</<code class="pilean-decl">Demo.Figures.other</' "$d/site/Guide/index.html"
want "figures-page-unknown: a block of a figure that the audit does not give" 1 \
  'figures: FAIL: "Demo.Figures.other": the page Guide shows the figure without a label; the audit gives no ok line' "$(figures_in "$d")"
d="$(fresh figures-page-theorem)"; sed -i '' -e 's/<code class="pilean-decl">Demo.Figures.wheel_spec</<code class="pilean-decl">Demo.Figures.other_spec</' "$d/site/Figures-of-Proved-Statements/Wheel/index.html"
want "figures-page-theorem: a block that names another theorem than the audit gives" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the page Figures-of-Proved-Statements/Wheel shows the theorem "Demo.Figures.other_spec"; the audit gives the theorems "Demo.Figures.wheel_spec"' "$(figures_in "$d")"
d="$(fresh figures-page-own)"; sed -i '' -e 's/data-pilean-standing="illustration" data-pilean-theorems /data-pilean-standing="linked" data-pilean-theorems="Demo.Figures.frame_spec" /' "$d/site/Figures/Demo.Figures.frame/index.html"
want "figures-page-own: a figure's own page with another standing" 1 \
  'figures: FAIL: "Demo.Figures.frame": the audit gives illustration with the theorems none; the figure'"'"'s own page Figures/Demo.Figures.frame/index.html has "linked" with the theorems "Demo.Figures.frame_spec"' "$(figures_in "$d")"
d="$(fresh figures-page-own-theorems)"; sed -i '' -e 's/data-pilean-theorems="Demo.Figures.wheel_spec"/data-pilean-theorems="Demo.Figures.wheel_spec Demo.Figures.more"/' "$d/site/Figures/Demo.Figures.wheel/index.html"
want "figures-page-own-theorems: a figure's own page with other theorems" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the audit gives linked with the theorems "Demo.Figures.wheel_spec"; the figure'"'"'s own page Figures/Demo.Figures.wheel/index.html has "linked" with the theorems "Demo.Figures.wheel_spec", "Demo.Figures.more"' "$(figures_in "$d")"
d="$(fresh figures-page-own-missing)"; rm -r "$d/site/Figures/Demo.Figures.wheel"
want "figures-page-own-missing: a figure without its own page" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the audit gives linked with the theorems "Demo.Figures.wheel_spec"; the figure'"'"'s own page Figures/Demo.Figures.wheel/index.html is not there' "$(figures_in "$d")"
d="$(fresh figures-page-own-second)"; mkdir "$d/site/Guide/More"; cp "$d/site/Figures/Demo.Figures.wheel/index.html" "$d/site/Guide/More/index.html"
want "figures-page-own-second: a second own page of a figure, in another folder" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the page Guide/More/index.html is a second own page of the figure, or not its page Figures/Demo.Figures.wheel/index.html' "$(figures_in "$d")"
outside="figures: FAIL: the page Guide/index.html: a label of a figure outside a figure block of the renderer's form"
d="$(fresh figures-page-form-quotes)"; sed -i '' -e "s|</main>|<span class='pilean-source-key pilean-source-linked'>Linked theorem</span></main>|" "$d/site/Guide/index.html"
want "figures-page-form-quotes: a label written with other quotation marks, outside a block" 1 "$outside" "$(figures_in "$d")"
d="$(fresh figures-page-form-reference)"; sed -i '' -e 's|</main>|<span class="pilean-source-key pilean-source-\&#108;inked">Linked theorem</span></main>|' "$d/site/Guide/index.html"
want "figures-page-form-reference: a label whose class is written with a character reference" 1 "$outside" "$(figures_in "$d")"
d="$(fresh figures-page-form-other-file)"; sed "s|</main>|<span class=\"pilean-source-key pilean-source-linked\">Linked theorem</span></main>|" "$d/site/Guide/index.html" >"$d/site/Guide/other.htm"
want "figures-page-form-other-file: a label on a page that is not an index.html" 1 \
  "figures: FAIL: the page Guide/other.htm: a label of a figure outside a figure block of the renderer's form" "$(figures_in "$d")"
d="$(fresh figures-site-link)"; ln -s "$d/site/Guide" "$d/site/Linked"
want "figures-site-link: a symbolic link in the site" 3 \
  "figures: FAIL: the site is not a tree that the release reads: Linked: a symbolic link, not a file or a folder" "$(figures_in "$d")"

echo "== the limit: a label in a form that the comparison does not read"
d="$(fresh form-not-read)"
sed -i '' -e 's|</main>|<span style="font-weight: 600; color: green">Linked theorem, an unconditional equation of the figure</span></main>|' "$d/site/Guide/index.html"
want "a label drawn without the renderer's classes passes (the stated limit of the page comparison)" 0 \
  "figures: 3 figures: 2 with a theorem, each given the label linked, with Lean's kernel accepting again what the label rests on; 1 illustration, which has no theorem" "$(figures_in "$d")"

echo "== audit-libs: the folders that the audit reads"
# compiled NAME TEXT: a stand-in compiled file NAME with the bytes TEXT
compiled() { mkdir -p "$(dirname "$1")"; printf '%s' "$2" >"$1"; }
# sealed_in DIR: a stand-in sealed directory at DIR (the root's library, the proofs package, a
# package, the audit's own package), with its SEAL
sealed_in() {
  compiled "$1/src/.lake/build/lib/lean/Ideil/Core.olean" core; compiled "$1/src/.lake/build/lib/lean/Ideil/Core.ir" core-ir
  compiled "$1/src/.lake/build/lib/lean/Main.olean" main; compiled "$1/src/.lake/build/lib/lean/Ideil/Core.ilean" not-read
  compiled "$1/src/proofs/.lake/build/lib/lean/IdeilProofs.olean" proofs; compiled "$1/src/proofs/.lake/build/lib/lean/Main.olean" main
  compiled "$1/src/.lake/packages/leantex/.lake/build/lib/lean/LeAnTeX.olean" leantex
  compiled "$1/src/.lake/packages/pilean/.lake/build/lib/lean/PILean.olean" pilean
  { echo "ideil-seal 1"; (cd "$1/src" && find .lake proofs -type f | LC_ALL=C sort | xargs shasum -a 256 | sed 's/^/file /'); } >"$1/SEAL"
}
# copies_in DIR: stand-in copies of phase A at DIR (the root's library again, the manual, a package)
copies_in() {
  compiled "$1/f1/lib/lean/Ideil/Core.olean" core; compiled "$1/f1/lib/lean/LeanTests/Unit.olean" unit
  compiled "$1/f3/lib/lean/Manual/Figures.olean" figures; compiled "$1/f3/lib/lean/Manual/Figures.olean.server" figures-server
  compiled "$1/f5/lib/lean/Verso.olean" verso; : >"$1/left-out.txt"; echo 0 >"$1/other-lean.txt"
}
# libs_case NAME: runs audit-libs for the case NAME on $T/NAME/{sealed,a,a.manifest}; prints its
# lines and `status N`
libs_case() { rd scripts/release-data.py audit-libs "$T/$1/sealed" "$T/$1/a" "$T/$1/a.manifest" "$T/$1/libs" "$T/$1/libs.manifest"; echo "status $?"; }
# libs_new NAME: the honest stand-ins for the case NAME (phase A's copies not yet taken)
libs_new() { rm -rf "${T:?}/$1"; mkdir -p "$T/$1"; sealed_in "$T/$1/sealed"; copies_in "$T/$1/pa"; }
# libs_take NAME: phase A's copies of the case NAME taken by the trusted walk
libs_take() { rd scripts/release-data.py take "$T/$1/pa" "$T/$1/a" "$T/$1/a.manifest" >/dev/null; }

libs_new libs-honest; libs_take libs-honest; out="$(libs_case libs-honest)"
want "audit-libs: the honest folders, with what was not used" 0 \
  "figures: the folders for the audit: 9 compiled files, 58 bytes: 5 of the sealed build (IDEiL's library, the proofs package and their packages), 4 of phase A (the manual and its packages; manifest $(shasum -a 256 "$T/libs-honest/a.manifest" | cut -d' ' -f1)); not used: 1 of phase A's files, which the sealed build also made, 0 of them with other bytes" "$out"
[ "$(printf '%s\n' "$out" | grep '^lib ' | tr '\n' ' ')" = "lib s1/lib/lean lib s2/lib/lean lib s3/lib/lean lib a1/lib/lean lib a3/lib/lean lib a5/lib/lean " ] \
  || { echo "  FAIL audit-libs does not print the folders, the sealed build's first"; bad=1; }
L="$T/libs-honest/libs"
[ "$(cat "$L/s1/lib/lean/Ideil/Core.olean")" = core ] && [ "$(cat "$L/a3/lib/lean/Manual/Figures.olean.server")" = figures-server ] \
  && [ ! -e "$L/a1/lib/lean/Ideil" ] && [ ! -e "$L/s1/lib/lean/Ideil/Core.ilean" ] && [ ! -e "$L/s2/lib/lean/Main.olean" ] \
  && [ -z "$(find "$L" -name 'PILean*')" ] && rd scripts/release-data.py check "$L" "$T/libs-honest/libs.manifest" \
  || { echo "  FAIL audit-libs: the folders are not the sealed build's files, phase A's other files and their manifest"; bad=1; }

# libs_refused NAME LINE: the case NAME must end with status 1, the exact line LINE and no folder
# for the audit that a caller could use (no manifest of it)
libs_refused() {
  local out; out="$(libs_case "$1")"; want "$1" 1 "$2" "$out"
  [ ! -e "$T/$1/libs.manifest" ] || { echo "  FAIL $1: a manifest of the folders was written"; bad=1; }
}
libs_new figures-libs-link; libs_take figures-libs-link; ln -s /etc/hosts "$T/figures-libs-link/a/f3/lib/lean/Hosts.olean"
libs_refused figures-libs-link "release-data: f3/lib/lean/Hosts.olean: a symbolic link, not a file or a folder"
libs_new figures-libs-hardlink; libs_take figures-libs-hardlink; ln "$T/figures-libs-hardlink/a/f5/lib/lean/Verso.olean" "$T/figures-libs-hardlink/a/f5/lib/lean/Twin.olean"
libs_refused figures-libs-hardlink "release-data: f5/lib/lean/Twin.olean: 2 hard links"
libs_new figures-libs-changed; libs_take figures-libs-changed; printf other >"$T/figures-libs-changed/a/f5/lib/lean/Verso.olean"
libs_refused figures-libs-changed "release-data: f5/lib/lean/Verso.olean: not as the manifest of phase A's copies lists it"
libs_new figures-libs-added; libs_take figures-libs-added; printf more >"$T/figures-libs-added/a/f5/lib/lean/More.olean"
libs_refused figures-libs-added "release-data: f5/lib/lean/More.olean: not as the manifest of phase A's copies lists it"
libs_new figures-libs-name; printf notes >"$T/figures-libs-name/pa/f5/lib/lean/notes.txt"; libs_take figures-libs-name
libs_refused figures-libs-name "release-data: f5/lib/lean/notes.txt: not a compiled file in a folder f<i>/lib/lean of phase A's copies"
libs_new figures-libs-folder; compiled "$T/figures-libs-folder/pa/extra/lib/lean/X.olean" x; libs_take figures-libs-folder
libs_refused figures-libs-folder "release-data: extra/: not a folder f<i>/lib/lean of phase A's copies"
libs_new figures-libs-base; compiled "$T/figures-libs-base/pa/f5/lib/lean/Lean/Elab.olean" x; libs_take figures-libs-base
libs_refused figures-libs-base "release-data: f5/lib/lean/Lean/Elab.olean: a module of a library that the audit reads from its own folders"
libs_new figures-libs-audit-own; compiled "$T/figures-libs-audit-own/pa/f5/lib/lean/PILean/Trust.olean" x; libs_take figures-libs-audit-own
libs_refused figures-libs-audit-own "release-data: f5/lib/lean/PILean/Trust.olean: a module of a library that the audit reads from its own folders"
libs_new figures-libs-two-folders; compiled "$T/figures-libs-two-folders/pa/f5/lib/lean/Manual/Figures.olean" other; libs_take figures-libs-two-folders
libs_refused figures-libs-two-folders "release-data: f5/lib/lean/Manual/Figures.olean: its module is in two folders of phase A's copies"
libs_new figures-libs-sealed-link; libs_take figures-libs-sealed-link
f="$T/figures-libs-sealed-link/sealed/src/.lake/build/lib/lean/Ideil/Core.olean"; mv "$f" "$f.real"; ln -s "$f.real" "$f"
libs_refused figures-libs-sealed-link "release-data: the sealed file .lake/build/lib/lean/Ideil/Core.olean: not a regular file with one name"
libs_new figures-libs-sealed-hardlink; libs_take figures-libs-sealed-hardlink
f="$T/figures-libs-sealed-hardlink/sealed/src/.lake/build/lib/lean/Ideil/Core.olean"; ln "$f" "$f.twin"
libs_refused figures-libs-sealed-hardlink "release-data: the sealed file .lake/build/lib/lean/Ideil/Core.olean: not a regular file with one name"
libs_new figures-libs-sealed-folder-link; libs_take figures-libs-sealed-folder-link
f="$T/figures-libs-sealed-folder-link/sealed/src/.lake/build/lib/lean/Ideil"; mv "$f" "$f.real"; ln -s "$f.real" "$f"
libs_refused figures-libs-sealed-folder-link "release-data: the sealed file .lake/build/lib/lean/Ideil/Core.ir: Not a directory"
libs_new figures-libs-sealed-changed; libs_take figures-libs-sealed-changed; printf cOre >"$T/figures-libs-sealed-changed/sealed/src/.lake/build/lib/lean/Ideil/Core.olean"
libs_refused figures-libs-sealed-changed "release-data: the sealed file .lake/build/lib/lean/Ideil/Core.olean: not the bytes that SEAL lists"
libs_new figures-libs-no-sealed; libs_take figures-libs-no-sealed; echo "ideil-seal 1" >"$T/figures-libs-no-sealed/sealed/SEAL"
libs_refused figures-libs-no-sealed "release-data: the audit's folders: 0 files of the sealed build and 5 of phase A"
libs_new figures-libs-exists; libs_take figures-libs-exists; mkdir "$T/figures-libs-exists/libs"
libs_refused figures-libs-exists "release-data: $T/figures-libs-exists/libs exists"

libs_new libs-differs; printf cOre >"$T/libs-differs/pa/f1/lib/lean/Ideil/Core.olean"; libs_take libs-differs; out="$(libs_case libs-differs)"
want "audit-libs: a file of phase A that the sealed build also made, with other bytes, is not used and is counted" 0 \
  "figures: the folders for the audit: 9 compiled files, 58 bytes: 5 of the sealed build (IDEiL's library, the proofs package and their packages), 4 of phase A (the manual and its packages; manifest $(shasum -a 256 "$T/libs-differs/a.manifest" | cut -d' ' -f1)); not used: 1 of phase A's files, which the sealed build also made, 1 of them with other bytes" "$out"
[ "$(cat "$T/libs-differs/libs/s1/lib/lean/Ideil/Core.olean")" = core ] || { echo "  FAIL libs-differs: the file is not the sealed build's"; bad=1; }
libs_new libs-two-sealed; printf other >"$T/libs-two-sealed/sealed/src/proofs/.lake/build/lib/lean/Main.olean"
(cd "$T/libs-two-sealed/sealed/src" && { echo "ideil-seal 1"; find .lake proofs -type f | LC_ALL=C sort | xargs shasum -a 256 | sed 's/^/file /'; } >../SEAL)
libs_take libs-two-sealed; out="$(libs_case libs-two-sealed)"
want "audit-libs: a module that two sealed folders hold with different files is in neither, and is named" 0 "left-out Main" "$out"
[ -z "$(find "$T/libs-two-sealed/libs" -name 'Main.olean')" ] || { echo "  FAIL libs-two-sealed: the module was copied"; bad=1; }

if [ "$bad" = 0 ]; then echo "release-figures: PASS ($cases cases: the plants refused, the honest runs passed, the pinned state takes no output)"
else echo "release-figures: FAIL"; fi
exit "$bad"
