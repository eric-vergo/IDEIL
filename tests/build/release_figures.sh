#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The release's comparison of PILean's audit of the figures, and the folders that the audit reads,
# on planted faults (docs/design/release-figure-audit.md, "What phase A can and cannot do"):
# `scripts/release-data.py figures` and `audit-libs`, run as a release runs them
# (`/usr/bin/python3 -I -S`), on the honest fixture tests/fixtures/release-figures and on one copy
# of it for each plant.
#   bash tests/build/release_figures.sh
# 1. The pinned layout. The script has the one line `AUDIT_LAYOUT = 2`, the layout of figure records
#    that the audit of the pinned PILean names. A copy whose line reads `AUDIT_LAYOUT = None` takes
#    no output as an audit's result: status 3 and the line that says so.
# 2. A copy of the script with the fixture's record of the site's files beside it runs every case
#    below. `mark-audited` writes PILean's lead and text for an audited label into the own pages of
#    the figures with a theorem, only after the whole comparison passed, and `figures --pilean`
#    then requires them.
# 3. The honest fixture passes with its three lines: the first says "by the audit's lines", the
#    second gives no digest of the record of statements (only its theorem names are compared), the
#    third says what was not looked at. No line of any case says proved, verified or checked.
# 4. Each plant of `figures` ends with its status and its exact line: 1 for a figure that failed
#    or a page that has a problem, 3 for an audit that did not run to a result the release takes
#    (no first line, no layout, another identity, a refusal, no summary, wrong counts, a second
#    line of a figure or of the sandbox, a line that such a run never has) or a result that cannot
#    be compared (a missing or empty record, a record that is a link or a FIFO, a manifest with a
#    key twice, a link in the site).
# 5. The pages. The fixture's pages have the three forms in which PILean's renderer shows a label
#    (a figure block's source line, a figure's own page, an entry of the list of figures). A plant
#    changes one of them, or puts the renderer's class of a label in another place: an illustration
#    shown as linked in a whole block, on its own page or in the list; a hidden or commented Source
#    item; a tag that names another figure; a comment, a hidden part, a style, a frame or another
#    figure in a block; a block whose opening tag stands in a comment; a document inside the page;
#    other quotation marks, capitals, character references; a file that is not a page.
# 6. A limit that remains: a page that says a label in plain words, without the renderer's class
#    names, passes. The case states that limit; it holds no release.
# 7. The site's style sheets, scripts and loads (docs/design/release-site-assets.md). The copy of
#    the script has the fixture's record tests/fixtures/release-figures/site-assets.txt beside it,
#    as a release has scripts/site-assets.txt. A plant gives the site a style or a script that is
#    not the record's, by each route: a changed style sheet, script file or font; a file that the
#    record does not list; an inline style or script; a style attribute; an event handler; an SVG,
#    a frame, an object in a page; a script or a style in an SVG file; another base, a meta tag, a
#    link of another kind; an address of a script, a style sheet or a link with another scheme;
#    the data of the scripts with code, markup or a label's class; the record's files in another
#    order; markup that is not plain tags; a picture's name on other bytes; a record that is
#    missing, a link or of another form; an address of the scripts' data that is no path of the
#    site or names a page that is not there; a base or a load inside noscript; an element that a
#    browser reads in another mode; a link from the server's root or above the site; a page with
#    the order of another path. The pages that scripts/proved-pages.py writes pass when
#    they are put into the site, and scripts/site-assets.txt has their lines. `site-assets` prints
#    the fixture's tracked record, and no record for a site with a style attribute.
# 8. `audit-libs` puts the honest folders together, and refuses a symbolic link, a file with two
#    names, a changed sealed file, a name outside the allowed set, a module under a root of the
#    toolchain's or PILean's library (the roots are compared with scripts/toolchain-pins.txt), a
#    name that differs only in letter case from a sealed one, a module in two folders, a SEAL or a
#    manifest of another form, an existing manifest; a file of phase A that the sealed build also
#    made is not used and is counted; a module of phase A under a root of the sealed build is
#    copied, counted apart and named.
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

# figures_in DIR [STATUS [IDENTITY [STDERR]]]: `figures` of the copy of the script on the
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

# want_start NAME STATUS START OUTPUT: as want, for a line of OUTPUT that starts with START
want_start() {
  cases=$((cases + 1))
  if [ "$(printf '%s\n' "$4" | tail -n 1)" = "status $2" ] && printf '%s\n' "$4" | cut -c1-${#3} | grep -qxF -- "$3"; then echo "  ok   $1"
  else echo "  FAIL $1 (wanted status $2 and a line that starts: $3)"; printf '%s\n' "$4" | cut -c1-600 | sed 's/^/       | /'; bad=1; fi
}

honest_first="figures: by the audit's lines: 3 figures: 2 with a theorem, each given the label linked, with Lean's kernel accepting again what the label rests on; 1 illustration, which has no theorem"
not_run="figures: the audit did not run; this build says nothing about the figures"
no_compare="figures: the audit's result could not be compared; this build says nothing about the figures"
one="figures: the audit does not give 1 figure the label that this build shows"

echo "== the pinned layout"
[ "$(grep -c '^AUDIT_LAYOUT = ' scripts/release-data.py)" = 1 ] && grep -qx 'AUDIT_LAYOUT = 2' scripts/release-data.py \
  || { echo "  FAIL scripts/release-data.py does not hold the one line AUDIT_LAYOUT = 2"; bad=1; }
mkdir "$T/rd" "$T/rd-none" && cp scripts/build-manifest.py scripts/release-data.py "$T/rd/" && cp "$fx/site-assets.txt" "$T/rd/site-assets.txt"
cp scripts/build-manifest.py "$fx/site-assets.txt" "$T/rd-none/" && sed 's/^AUDIT_LAYOUT = 2$/AUDIT_LAYOUT = None/' scripts/release-data.py >"$T/rd-none/release-data.py"
d="$(fresh pinned)"
out="$(rd "$T/rd-none/release-data.py" figures "$d/audit.txt" --exit 0 --stderr "$T/empty" --identity "$ident" \
  --record "$d/figure-audit.txt" --statements "$d/figure-statements.txt" --site "$d/site"; echo "status $?")"
want "a script without a pinned layout: the honest fixture is no audit's result" 3 "$not_run" "$out"
printf '%s\n' "$out" | grep -q '^figures: FAIL: this revision pins no layout of the audit.s figure records (AUDIT_LAYOUT of scripts/release-data.py)' \
  || { echo "  FAIL a script without a pinned layout does not say so"; bad=1; }

echo "== the honest fixture"
d="$(fresh honest)"; out="$(figures_in "$d")"
want "the honest fixture passes and says what was not looked at" 0 \
  "figures: not looked at: the pictures and the text files of the site; the statements as the pages print them; the hashes of statements in manual/figure-statements.txt; PILean's rules; what the scripts of scripts/site-assets.txt do with the markup and the data of the pages; a label that a page says in plain words, in a picture or with other classes of the recorded style sheets; and a browser that does not read a page as the HTML standard says. A crafted compiled file of phase A can make the audit print a false line" "$out"
want "the honest fixture: the figures by their labels, as the audit's lines give them" 0 "$honest_first" "$out"
want "the honest fixture: the record by its digest, the forms on the pages, the record of statements by its names" 0 \
  "figures: the audit's lines are those of manual/figure-audit.txt $(shasum -a 256 "$d/figure-audit.txt" | cut -d' ' -f1), of the site's manifest of figures, and of the renderer's forms on the pages (3 blocks, 2 in Figures of Proved Statements, 3 figure pages, 3 entries of the list of figures, in 10 pages); the theorems' names are those that manual/figure-statements.txt names; every style sheet, script and font of the site, and the order in which each page loads them, is that of scripts/site-assets.txt $(shasum -a 256 "$fx/site-assets.txt" | cut -d' ' -f1)" "$out"
[ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 4 ] || { echo "  FAIL the honest fixture prints other lines"; bad=1; }
! printf '%s\n' "$out" | grep -q "$(shasum -a 256 "$d/figure-statements.txt" | cut -d' ' -f1)" \
  || { echo "  FAIL the honest fixture prints the digest of the record of statements, whose hashes are not read"; bad=1; }
d="$(fresh quoted-field)"
sed -i '' -e 's|^  statement: "Demo.Figures.wheel_spec".*|  statement: "Demo.Figures.wheel_spec", as the audit prints it: "x\\nok: \\"Demo.Figures.frame\\" linked"|' "$d/audit.txt"
want "a quoted field that holds the text of an ok line is not a line (the fixture still passes)" 0 "$honest_first" "$(figures_in "$d")"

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
d="$(fresh figures-confined-twice)"; sed -i '' -n -e '/^confined: /p' -e p "$d/audit.txt"
want "figures-confined-twice: two lines confined" 3 "figures: FAIL: the audit's run was not confined (its lines confined and unconfined)" "$(figures_in "$d")"
d="$(fresh figures-trusted-libraries-line)"
sed -i '' -e 's|^  axioms: "Demo.Figures.wheel_spec".*|&\'$'\n''  trusted libraries: "Mathlib"|' "$d/audit.txt"
want "figures-trusted-libraries-line: a line trusted libraries under a figure that says none" 3 \
  "figures: FAIL: the audit's run takes a library as given (a line trusted or trusted libraries); the release gives it none" "$(figures_in "$d")"
d="$(fresh figures-nothing-established-line)"
sed -i '' -e 's|^summary: |nothing established: the audit classified no figure\'$'\n''&|' "$d/audit.txt"
want "figures-nothing-established-line: a line nothing established in a run with figures" 3 \
  "figures: FAIL: the audit's output has a line nothing established" "$(figures_in "$d")"
d="$(fresh figures-leading-zero)"; summary_with "$d" 's/ ok=3 / ok=03 /'
want_start "figures-leading-zero: a count with a leading zero" 3 "figures: FAIL: PILean's audit did not run to its summary (exit 0): the last line is summary: figures=3 ok=03 " "$(figures_in "$d")"
d="$(fresh figures-output-link)"; mv "$d/audit.txt" "$d/audit-real.txt"; ln -s "$d/audit-real.txt" "$d/audit.txt"
want "figures-output-link: an audit output that is a symbolic link" 3 "figures: FAIL: the audit's output cannot be read (Too many levels of symbolic links)" "$(figures_in "$d")"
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
d="$(fresh figures-record-link)"; mv "$d/figure-audit.txt" "$d/record-real.txt"; ln -s "$d/record-real.txt" "$d/figure-audit.txt"
want "figures-record-link: a record that is a symbolic link" 3 "figures: FAIL: the record manual/figure-audit.txt cannot be read (Too many levels of symbolic links)" "$(figures_in "$d")"
d="$(fresh figures-record-fifo)"; mv "$d/figure-audit.txt" "$d/record-real.txt"; mkfifo "$d/figure-audit.txt"
want "figures-record-fifo: a record that is a FIFO does not hold the comparison" 3 "figures: FAIL: the record manual/figure-audit.txt is not a file" "$(figures_in "$d")"
d="$(fresh figures-statements-twice)"; sed -i '' -n -e '/^theorem Demo.Figures.wheel_spec /p' -e p "$d/figure-statements.txt"
want_start "figures-statements-twice: a theorem twice in the record of statements" 3 "figures: FAIL: the record manual/figure-statements.txt: line " "$(figures_in "$d")"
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
d="$(fresh figures-manifest-key-twice)"; sed -i '' -e 's/"standing": "illustration"/"standing": "linked", "standing": "illustration"/' "$d/$man"
want "figures-manifest-key-twice: an entry with two standings, of which PILean's reader and this one would keep different ones" 3 \
  "figures: FAIL: the site's manifest of figures is not JSON, or an object of it has a key twice" "$(figures_in "$d")"
d="$(fresh figures-manifest-empty)"; echo '{"format": "pilean-manifest-8", "files": []}' >"$d/$man"
want "figures-manifest-empty" 3 "figures: FAIL: the site's manifest of figures lists no file" "$(figures_in "$d")"
d="$(fresh figures-manifest-none)"; rm "$d/$man"
want "figures-manifest-none: no manifest" 3 "figures: FAIL: the site's manifest of figures cannot be read (No such file or directory)" "$(figures_in "$d")"
d="$(fresh no-block)"; mv "$d/site/Guide" "$d/moved-away"
want "a figure need not have a block on a page: the fixture without the page Guide passes" 0 "$honest_first" "$(figures_in "$d")"

echo "== the pages: the renderer's forms, and nothing of them anywhere else"
G=site/Guide/index.html; C=site/Figures-of-Proved-Statements; F=site/Figures
outside="figures: FAIL: the page Guide/index.html: a class or an attribute of a figure's label outside the renderer's forms"
not_form='figures: FAIL: "Demo.Figures.frame": the page Guide/index.html: its figure block is not of the renderer'"'"'s form: '
src='<span class="pilean-source-item"><span class="pilean-source-key">Source</span>'
free='<span class="pilean-source-key pilean-source-linked">Linked theorem, an unconditional equation of the figure</span>'
# as_frame FILE: the page FILE of the chapter with the figure wheel named frame in every place (a
# whole block of the renderer's form that shows the illustration with the label linked), and with
# the base of a page of the Guide's depth
as_frame() { sed -e 's/Demo\.Figures\.wheel/Demo.Figures.frame/g' -e 's|<base href="./../../"/>|<base href="./../"/>|' "$1"; }
d="$(fresh figures-page-label)"; as_frame "$d/$C/Wheel/index.html" >"$d/$G"
out="$(figures_in "$d")"
want "figures-page-label: an illustration shown as linked, in a whole block" 1 \
  'figures: FAIL: "Demo.Figures.frame": the page Guide shows linked; the audit gives illustration' "$out"
want "figures-page-label: the last line" 1 "$one" "$out"
d="$(fresh figures-page-eighth)"; mkdir "$d/$C/Frame"; as_frame "$d/$C/Wheel/index.html" >"$d/$C/Frame/index.html"
sed -i '' -e 's/All two pictures/All three pictures/' "$d/$C/index.html"
want "figures-page-eighth: one more figure in the chapter Figures of Proved Statements, its sentence changed too" 1 \
  'figures: FAIL: "Demo.Figures.frame": the page Figures-of-Proved-Statements/Frame shows linked; the audit gives illustration' "$(figures_in "$d")"
d="$(fresh figures-page-twice)"; mkdir "$d/$C/Again"; cp "$d/$C/Wheel/index.html" "$d/$C/Again/index.html"
sed -i '' -e 's/All two pictures/All three pictures/' "$d/$C/index.html"
want "figures-page-twice: one linked figure shown twice in the chapter" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the chapter Figures of Proved Statements shows the figure twice' "$(figures_in "$d")"
d="$(fresh figures-page-number)"; sed -i '' -e 's/All two pictures/All seven pictures/' "$d/$C/index.html"
out="$(figures_in "$d")"
want "figures-page-number: the chapter's sentence gives another number" 1 \
  'figures: FAIL: the chapter Figures of Proved Statements shows 2 figures and says "All seven pictures of this chapter"' "$out"
want "figures-page-number: the last line names no figure" 1 \
  "figures: the pages or the records have 1 problem; this build does not show what the audit gives" "$out"
d="$(fresh figures-page-unlabelled)"; cp "$d/$G" "$d/$C/Split/index.html"
want "figures-page-unlabelled: a figure without a theorem in the chapter" 1 \
  'figures: FAIL: "Demo.Figures.frame": the page Figures-of-Proved-Statements/Split shows the figure in the chapter Figures of Proved Statements without a linked theorem' "$(figures_in "$d")"
d="$(fresh figures-page-unknown)"; sed -i '' -e 's/Demo\.Figures\.frame/Demo.Figures.other/g' "$d/$G"
want "figures-page-unknown: a block of a figure that the audit does not give" 1 \
  'figures: FAIL: "Demo.Figures.other": the page Guide shows the figure without a label; the audit gives no ok line' "$(figures_in "$d")"
d="$(fresh figures-page-theorem)"; sed -i '' -e 's/<code class="pilean-decl">Demo.Figures.wheel_spec</<code class="pilean-decl">Demo.Figures.other_spec</' "$d/$C/Wheel/index.html"
want "figures-page-theorem: a block that names another theorem than the audit gives" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the page Figures-of-Proved-Statements/Wheel shows the theorem "Demo.Figures.other_spec"; the audit gives the theorems "Demo.Figures.wheel_spec"' "$(figures_in "$d")"
d="$(fresh figures-page-tag-name)"; sed -i '' -e 's/data-lean-decl="Demo.Figures.split"/data-lean-decl="Demo.Figures.frame"/' "$d/$C/Split/index.html"
want "figures-page-tag-name: a block whose tag names another figure than its Source item" 1 \
  'figures: FAIL: "Demo.Figures.split": the page Figures-of-Proved-Statements/Split/index.html: its figure block is not of the renderer'"'"'s form: the tag names Demo.Figures.frame and the Source item Demo.Figures.split' "$(figures_in "$d")"
d="$(fresh figures-page-label-words)"; sed -i '' -e 's/">Linked theorem, an unconditional equation of the figure</">Linked theorem</' "$d/$C/Wheel/index.html"
want "figures-page-label-words: a label with other words than the renderer's" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the page Figures-of-Proved-Statements/Wheel/index.html: its figure block is not of the renderer'"'"'s form: the label linked with other words than the renderer'"'"'s' "$(figures_in "$d")"
whole="figures: FAIL: the page Guide/index.html: a form of the renderer that is not whole: "
d="$(fresh figures-page-hidden-source)"
sed -i '' -e "s|$src|<span class=\"pilean-source-item\" hidden><span class=\"pilean-source-key\">Source</span><code class=\"pilean-decl\">Demo.Figures.split</code></span>&|" "$d/$G"
want_start "figures-page-hidden-source: a hidden first Source item that names another figure" 1 "$whole" "$(figures_in "$d")"
d="$(fresh figures-page-comment-source)"; sed -i '' -e "s|$src|<!--$src<code>Demo.Figures.split</code></span>-->&|" "$d/$G"
want_start "figures-page-comment-source: a Source item in a comment before the real one" 1 "$whole" "$(figures_in "$d")"
d="$(fresh figures-page-hidden-name)"; sed -i '' -e "s|$src|&<i hidden>Demo.Figures.split</i>|" "$d/$G"
want_start "figures-page-hidden-name: a hidden name inside the Source item" 1 "$whole" "$(figures_in "$d")"
d="$(fresh figures-page-comment)"; sed -i '' -e 's|<span class="pilean-figure-text">|&<!-- x -->|' "$d/$G"
want_start "figures-page-comment: a comment in a block" 1 "${not_form}markup that is not a plain tag: " "$(figures_in "$d")"
d="$(fresh figures-page-end-tag)"; sed -i '' -e 's|<span class="pilean-figure-text">|</FIGURE >&|' "$d/$G"
want_start "figures-page-end-tag: an end of a figure that a browser reads, in a block" 1 "${not_form}markup that is not a plain tag: " "$(figures_in "$d")"
d="$(fresh figures-page-hidden)"; sed -i '' -e 's|<span class="pilean-figure-text">|<span class="pilean-figure-text" hidden>|' "$d/$G"
want "figures-page-hidden: the attribute hidden in a block" 1 "${not_form}the attribute hidden" "$(figures_in "$d")"
d="$(fresh figures-page-style)"; sed -i '' -e 's|<span class="pilean-figure-text">|<span class="pilean-figure-text" style="display: none">|' "$d/$G"
want "figures-page-style: the attribute style in a block" 1 "${not_form}the attribute style" "$(figures_in "$d")"
d="$(fresh figures-page-frame)"; sed -i '' -e 's|<span class="pilean-figure-text">|<iframe src="x"></iframe>&|' "$d/$G"
want "figures-page-frame: a frame of another document in a block" 1 "${not_form}the element iframe" "$(figures_in "$d")"
d="$(fresh figures-page-nested)"; sed -i '' -e 's|<span class="pilean-figure-text">|<figure class="x"></figure>&|' "$d/$G"
want "figures-page-nested: another figure in a block" 1 "${not_form}no opening tag of the renderer's form" "$(figures_in "$d")"
d="$(fresh figures-page-open-tag-in-comment)"
sed -i '' -e "s|</main>|<!-- <figure class=\"pilean-figure\"> --><p>Source: Demo.Figures.frame</p>$free<!-- </figure> --></main>|" "$d/$G"
want "figures-page-open-tag-in-comment: a label after a block whose opening tag stands in a comment" 1 "$outside" "$(figures_in "$d")"
d="$(fresh figures-page-srcdoc)"
sed -i '' -e 's|</main>|<iframe srcdoc="\&lt;span class=\&quot;pilean-source-key pilean-source-\&amp;#108;inked\&quot;\&gt;Linked theorem\&lt;/span\&gt;"></iframe></main>|' "$d/$G"
out="$(figures_in "$d")"
want "figures-page-srcdoc: a label in a document inside the page, its class written with a reference to a reference" 1 "$outside" "$out"
want "figures-page-srcdoc: the attribute is named" 1 "figures: FAIL: the page Guide/index.html: the attribute srcdoc (a document inside the page)" "$out"
d="$(fresh figures-page-form-quotes)"; sed -i '' -e "s|</main>|<span class='pilean-source-key pilean-source-linked'>Linked theorem</span></main>|" "$d/$G"
want "figures-page-form-quotes: a label written with other quotation marks" 1 "$outside" "$(figures_in "$d")"
d="$(fresh figures-page-form-reference)"; sed -i '' -e 's|</main>|<span class="pilean-source-key pilean-source-\&#108;inked">Linked theorem</span></main>|' "$d/$G"
want "figures-page-form-reference: a label whose class is written with a character reference" 1 "$outside" "$(figures_in "$d")"
d="$(fresh figures-page-form-capitals)"; sed -i '' -e 's|</main>|<span class="PILEAN-SOURCE-LINKED">Linked theorem</span></main>|' "$d/$G"
want "figures-page-form-capitals: a label's class in capitals, as the only class" 1 "$outside" "$(figures_in "$d")"
d="$(fresh figures-page-not-a-block)"; sed -i '' -e 's|</main>|<FIGURE CLASS="pilean-figure"><p>Source: Demo.Figures.frame. Linked theorem.</p></FIGURE></main>|' "$d/$G"
want "figures-page-not-a-block: a figure of the renderer's class that is not a block" 1 \
  "figures: FAIL: the page Guide/index.html: a figure of the renderer's class that is not a block of the renderer's form" "$(figures_in "$d")"
d="$(fresh figures-page-note)"; sed -i '' -e 's|</main>|<!-- a note --></main>|' "$d/$G"
want "figures-page-note: a comment on a page that shows a figure" 1 \
  "figures: FAIL: the page Guide/index.html: a comment on a page that shows a figure's label" "$(figures_in "$d")"
in_file="a class or an attribute of a figure's label in a file that is not a page, or character references that the comparison does not read"
for name in other.htm LABEL.HTML label.xhtml; do
  d="$(fresh "figures-page-named-$name")"; printf '%s' "$free" >"$d/site/Guide/$name"
  want "figures-page-named: a label on the page $name" 1 \
    "figures: FAIL: the page Guide/$name: a class or an attribute of a figure's label outside the renderer's forms" "$(figures_in "$d")"
done
for name in label.svg label.xml label.xht label.shtml label.mhtml label.txt label.json; do
  d="$(fresh "figures-file-$name")"; printf '<svg xmlns="http://www.w3.org/2000/svg"><foreignObject>%s</foreignObject></svg>' "$free" >"$d/site/Guide/$name"
  want "figures-file: a label in the file $name" 1 "figures: FAIL: the file Guide/$name: $in_file" "$(figures_in "$d")"
done
d="$(fresh figures-file-wide)"; printf '%s' "$free" | iconv -f UTF-8 -t UTF-16LE >"$d/site/Guide/label.bin"
want "figures-file-wide: a label in two-byte characters" 1 "figures: FAIL: the file Guide/label.bin: $in_file" "$(figures_in "$d")"
shows="the standing that the page shows is not one section of the renderer's form with the standing and the theorems of the page's attributes"
linked_words='Linked theorem, an unconditional equation of the figure: <code class="pilean-decl">Demo.Figures.frame_spec</code>'
d="$(fresh figures-page-own)"; sed -i '' -e 's/data-pilean-standing="illustration" data-pilean-theorems /data-pilean-standing="linked" data-pilean-theorems="Demo.Figures.frame_spec" /' "$d/$F/Demo.Figures.frame/index.html"
want "figures-page-own: an own page whose attributes say linked and whose section does not" 1 \
  "figures: FAIL: \"Demo.Figures.frame\": the page Figures/Demo.Figures.frame/index.html: $shows" "$(figures_in "$d")"
d="$(fresh figures-page-own-visible)"
sed -i '' -e "s|pilean-standing-illustration|pilean-standing-linked|; s|Illustration: it has no theorem\\.|$linked_words|" "$d/$F/Demo.Figures.frame/index.html"
want "figures-page-own-visible: an own page whose section shows linked and whose attributes do not" 1 \
  "figures: FAIL: \"Demo.Figures.frame\": the page Figures/Demo.Figures.frame/index.html: $shows" "$(figures_in "$d")"
d="$(fresh figures-page-own-both)"
sed -i '' -e 's/data-pilean-standing="illustration" data-pilean-theorems /data-pilean-standing="linked" data-pilean-theorems="Demo.Figures.frame_spec" /' \
  -e "s|pilean-standing-illustration|pilean-standing-linked|; s|Illustration: it has no theorem\\.|$linked_words|" "$d/$F/Demo.Figures.frame/index.html"
want "figures-page-own-both: an own page that shows an illustration as linked in its attributes and its section" 1 \
  'figures: FAIL: "Demo.Figures.frame": the audit gives illustration with the theorems none; the figure'"'"'s own page Figures/Demo.Figures.frame/index.html has "linked" with the theorems "Demo.Figures.frame_spec"' "$(figures_in "$d")"
d="$(fresh figures-page-own-theorems)"
sed -i '' -e 's/data-pilean-theorems="Demo.Figures.wheel_spec"/data-pilean-theorems="Demo.Figures.wheel_spec Demo.Figures.more"/' \
  -e 's|<code class="pilean-decl">Demo.Figures.wheel_spec</code></p>|<code class="pilean-decl">Demo.Figures.wheel_spec</code>, <code class="pilean-decl">Demo.Figures.more</code></p>|' "$d/$F/Demo.Figures.wheel/index.html"
want "figures-page-own-theorems: a figure's own page with other theorems" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the audit gives linked with the theorems "Demo.Figures.wheel_spec"; the figure'"'"'s own page Figures/Demo.Figures.wheel/index.html has "linked" with the theorems "Demo.Figures.wheel_spec", "Demo.Figures.more"' "$(figures_in "$d")"
d="$(fresh figures-page-own-missing)"; mv "$d/$F/Demo.Figures.wheel" "$d/moved-away"
want "figures-page-own-missing: a figure without its own page" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the audit gives linked with the theorems "Demo.Figures.wheel_spec"; the figure'"'"'s own page Figures/Demo.Figures.wheel/index.html is not there' "$(figures_in "$d")"
d="$(fresh figures-page-own-second)"; mkdir "$d/site/Guide/More"; cp "$d/$F/Demo.Figures.wheel/index.html" "$d/site/Guide/More/index.html"
want "figures-page-own-second: a second own page of a figure, in another folder" 1 \
  'figures: FAIL: "Demo.Figures.wheel": the page Guide/More/index.html is a second own page of the figure, or not its page Figures/Demo.Figures.wheel/index.html' "$(figures_in "$d")"
d="$(fresh figures-page-own-moved)"; mkdir "$d/site/Guide/Frame"; mv "$d/$F/Demo.Figures.frame/index.html" "$d/site/Guide/Frame/index.html"
want "figures-page-own-moved: a figure's own page at another path only" 1 \
  'figures: FAIL: "Demo.Figures.frame": the page Guide/Frame/index.html is a second own page of the figure, or not its page Figures/Demo.Figures.frame/index.html' "$(figures_in "$d")"
d="$(fresh figures-list-label)"
sed -i '' -e 's|pilean-standing-illustration">Claimed by the build: Illustration: it has no theorem|pilean-standing-linked">Claimed by the build: Linked theorem, an unconditional equation of the figure: <span class="pilean-standing-theorem"><code class="pilean-decl">Demo.Figures.frame_spec</code></span>|' "$d/$F/index.html"
want "figures-list-label: the list of figures shows an illustration as linked" 1 \
  'figures: FAIL: "Demo.Figures.frame": the list of figures on the page Figures/index.html shows linked with the theorems "Demo.Figures.frame_spec"; the audit gives illustration with the theorems none' "$(figures_in "$d")"
d="$(fresh figures-list-words)"
sed -i '' -e 's|Claimed by the build: Illustration: it has no theorem|Claimed by the build: Linked theorem|' "$d/$F/index.html"
want "figures-list-words: an entry of the list with other words than the renderer's" 1 \
  'figures: FAIL: "Demo.Figures.frame": the page Figures/index.html: its entry of the list of figures is not of the renderer'"'"'s form: not the words of an illustration' "$(figures_in "$d")"
d="$(fresh figures-site-link)"; ln -s "$d/site/Guide" "$d/site/Linked"
want "figures-site-link: a symbolic link in the site" 3 \
  "figures: FAIL: the site is not a tree that the release reads: Linked: a symbolic link, not a file or a folder" "$(figures_in "$d")"

echo "== the lead and the text of a label that the release's audit gave"
# marked_in DIR COMMAND: the command COMMAND (mark-audited, figures) with the audit's PILean on DIR
marked_in() {
  rd "$T/rd/release-data.py" "$2" "$1/audit.txt" --exit 0 --stderr "$T/empty" --identity "$ident" --record "$1/figure-audit.txt" \
    --statements "$1/figure-statements.txt" --site "$1/site" --pilean "$(printf 'e%.0s' $(seq 40))"
  echo "status $?"
}
audited_lead="Checked by the publisher's audit, if the build's compiled files are well formed:"
# the lead holds the word that no line of a comparison may say; the lines of a pass do not print it
d="$(fresh figures-audited)"; want "mark-audited: the honest fixture, then the comparison of what it wrote" 0 "$honest_first" "$(marked_in "$d" mark-audited)"
cases=$((cases + 1))
if [ "$(grep -rlF "$audited_lead" "$d/site" | wc -l | tr -d ' ')" = 2 ] && ! grep -qF "$audited_lead" "$d/$F/Demo.Figures.frame/index.html" \
    && grep -qF "(identity $ident, PILean eeeeeeee" "$d/$F/Demo.Figures.wheel/index.html"; then echo "  ok   the two pages with a theorem have the lead and the text"
else echo "  FAIL the pages that mark-audited wrote"; bad=1; fi
want "figures --pilean: the written pages pass again" 0 "$honest_first" "$(marked_in "$d" figures)"
shows_one="the standing that the page shows is not one section of the renderer's form with the standing and the theorems of the page's attributes"
want "figures-audited-plain: the written pages are not the build's own claim" 1 \
  "figures: FAIL: \"Demo.Figures.wheel\": the page Figures/Demo.Figures.wheel/index.html: $shows_one" "$(figures_in "$d")"
want "figures-audited-missing: pages without the lead, where the release's audit is required" 1 \
  "figures: FAIL: \"Demo.Figures.wheel\": the page Figures/Demo.Figures.wheel/index.html: $shows_one" "$(marked_in "$(fresh figures-audited-missing)" figures)"
d="$(fresh figures-audited-failed)"; sed -i '' -e 's/"Demo.Figures.frame" illustration/"Demo.Figures.frame" linked/' "$d/figure-audit.txt"
want "figures-audited-failed: a comparison that fails" 1 \
  'figures: FAIL: "Demo.Figures.frame": the audit gives illustration; the record manual/figure-audit.txt has linked' "$(marked_in "$d" mark-audited)"
cases=$((cases + 1))
if ! grep -rqF "$audited_lead" "$d/site"; then echo "  ok   figures-audited-failed: no page has the lead"
else echo "  FAIL figures-audited-failed: a page has the lead"; bad=1; fi

echo "== the limit: a label in plain words, without the renderer's classes"
d="$(fresh form-not-read)"
sed -i '' -e 's|</main>|<span class="fine-print">Linked theorem, an unconditional equation of the figure</span></main>|' "$d/$G"
want "a label in plain words with a class of no rule passes (a stated limit of the page comparison)" 0 "$honest_first" "$(figures_in "$d")"

echo "== the site's style sheets, scripts and loads (docs/design/release-site-assets.md)"
# sed_old TEXT, sed_new TEXT: TEXT as a pattern and as a replacement of a sed `s|…|…|` command
sed_old() { printf '%s' "$1" | sed -e 's/[][\\.*^$|]/\\&/g'; }
sed_new() { printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g'; }
# swap FILE OLD NEW: FILE with the text OLD, which it must hold, replaced by NEW
swap() {
  grep -qF -- "$2" "$1" || { echo "  FAIL the plant's text is not in $1: $2"; bad=1; }
  sed -i '' -e "s|$(sed_old "$2")|$(sed_new "$3")|" "$1"
}
# in_guide NAME MARKUP LINE: the case NAME: MARKUP at the end of the Guide page gives status 1 and LINE
in_guide() { local d; d="$(fresh "${1%%:*}")"; swap "$d/$G" "</main>" "$2</main>"; want "$1" 1 "$3" "$(figures_in "$d")"; }
# in_file NAME FILE OLD NEW LINE: the case NAME: OLD replaced by NEW in FILE of the site gives status 1 and LINE
in_file() { local d; d="$(fresh "${1%%:*}")"; swap "$d/site/$2" "$3" "$4"; want "$1" 1 "$5" "$(figures_in "$d")"; }
# with_file NAME FILE TEXT LINE: the case NAME: the file FILE of the site with the bytes TEXT gives status 1 and LINE
with_file() { local d; d="$(fresh "${1%%:*}")"; mkdir -p "$(dirname "$d/site/$2")"; printf '%b' "$3" >"$d/site/$2"; want "$1" 1 "$4" "$(figures_in "$d")"; }
pg="figures: FAIL: the page Guide/index.html: "
no_tag_end=", which is not of the element's list and no tag of the record"
no_page="${pg}its style sheets and scripts, or their order, are no page of the record for its path (SHA-256 "
base='<base href="./../"/>'
sheet='<link rel="stylesheet" href="book.css"/>'
style_block='<style>.pilean-source-partial, .pilean-standing-partial .pilean-standing-words { font-weight: 600; }</style>'

d="$(fresh site-sheet-changed)"; printf '.pilean-decl { display: none }\n' >>"$d/site/book.css"
want "site-sheet-changed: a style sheet that hides a name" 1 \
  "figures: FAIL: the file book.css: not the bytes of the record (SHA-256 $(shasum -a 256 "$d/site/book.css" | cut -d' ' -f1))" "$(figures_in "$d")"
d="$(fresh site-style-import-data)"; { printf '@import url("data:text/css,.pilean-decl{display:none}");\n'; cat "$fx/site/book.css"; } >"$d/site/book.css"
want "site-style-import-data: a style sheet that imports a sheet from a data address" 1 \
  "figures: FAIL: the file book.css: not the bytes of the record (SHA-256 $(shasum -a 256 "$d/site/book.css" | cut -d' ' -f1))" "$(figures_in "$d")"
d="$(fresh site-style-block)"; swap "$d/$G" "</head>" "<style>.pilean-decl { display: none }</style></head>"
want_start "site-style-block: an inline style in the head with a rule that hides a name" 1 "${pg}an inline style" "$(figures_in "$d")"
d="$(fresh site-style-lookalike)"; swap "$d/$G" "</main>" '<style>.fine-print { color: green; border: 1px solid }</style><span class="fine-print">Linked theorem</span></main>'
want_start "site-style-lookalike: a new rule that gives another element the look of a label" 1 "${pg}an inline style" "$(figures_in "$d")"
in_guide "site-style-attribute: a style attribute" '<p style="color: green">Linked theorem</p>' \
  "${pg}the tag '<p style=\"color: green\">'$no_tag_end"
d="$(fresh site-script-block)"; swap "$d/$G" "</main>" "<script>document.querySelector('main').append('Linked theorem')</script></main>"
want_start "site-script-block: a script that puts a label into the page when it opens" 1 "${pg}an inline script" "$(figures_in "$d")"
d="$(fresh site-script-byte)"; sed -i '' -e 's/const start = () => 0;/const start = () => 1;/' "$d/site/site.js"
want "site-script-byte: a script file with one other byte" 1 \
  "figures: FAIL: the file site.js: not the bytes of the record (SHA-256 $(shasum -a 256 "$d/site/site.js" | cut -d' ' -f1))" "$(figures_in "$d")"
with_file "site-script-extra: a script file that the record does not list" extra.js 'label();\n' \
  "figures: FAIL: the file extra.js: no file of the record, and of no kind that the comparison reads"
with_file "site-file-kind: a file of a kind that the comparison does not read" Guide/data.xml '<x/>\n' \
  "figures: FAIL: the file Guide/data.xml: no file of the record, and of no kind that the comparison reads"
d="$(fresh site-file-missing)"; rm "$d/site/site.js"
want "site-file-missing: a file of the record that the site does not have" 1 \
  "figures: FAIL: the site does not have the file site.js of the record scripts/site-assets.txt" "$(figures_in "$d")"
d="$(fresh site-font-changed)"; printf 'x' >>"$d/site/fonts/demo.woff2"
want_start "site-font-changed: a font with other bytes" 1 "figures: FAIL: the file fonts/demo.woff2: not the bytes of the record (SHA-256 " "$(figures_in "$d")"
in_guide "site-svg-inline: an SVG with a style in a page" '<svg><style>p { display: none }</style></svg>' "${pg}the element svg"
in_file "site-svg-file-style: an SVG file with a style" x.svg "<title>" "<style>text { display: none }</style><title>" \
  "figures: FAIL: the file x.svg: markup that is not a tag of the renderer's SVG elements: '<style>text { display: none }</style><ti'"
in_file "site-svg-file-script: an SVG file with a script" x.svg "<title>" "<script>label()</script><title>" \
  "figures: FAIL: the file x.svg: markup that is not a tag of the renderer's SVG elements: '<script>label()</script><title>A frame</'"
in_file "site-svg-file-handler: an SVG file with a handler" x.svg "<svg " '<svg onload="label()" ' "figures: FAIL: the file x.svg: the attribute onload"
in_file "site-base-other: a base to another place" Guide/index.html "$base" '<base href="https://example.org/"/>' \
  "${pg}a base that is not the one base of the page's depth: '<base href=\"https://example.org/\"/>'"
in_file "site-base-second: two bases" Guide/index.html "$base" "$base$base" "${pg}a base that is not the one base of the page's depth: '<base href=\"./../\"/>'"
d="$(fresh site-base-missing)"; swap "$d/$G" "$base" ""
want_start "site-base-missing: a page without its base" 1 "$no_page" "$(figures_in "$d")"
in_guide "site-handler: an event handler" '<p onclick="label()">x</p>' "${pg}the tag '<p onclick=\"label()\">'$no_tag_end"
in_file "site-handler-changed: the recorded handler with another text" Guide/index.html 'onclick="toc()"' 'onclick="label()"' \
  "${pg}the tag '<div class=\"toc-backdrop\" onclick=\"label()\">'$no_tag_end"
d="$(fresh site-asset-link)"; mv "$d/site/book.css" "$d/book.css"; ln -s "$d/book.css" "$d/site/book.css"
want "site-asset-link: a file of the record replaced by a link" 3 \
  "figures: FAIL: the site is not a tree that the release reads: book.css: a symbolic link, not a file or a folder" "$(figures_in "$d")"
in_guide "site-meta-refresh: a meta tag that leads to another page" '<meta http-equiv="refresh" content="0; url=https://example.org/"/>' \
  "${pg}the tag '<meta http-equiv=\"refresh\" content=\"0; url=https://example.o'$no_tag_end"
in_guide "site-link-other: a link of another kind" '<link rel="import" href="book.css"/>' "${pg}the tag '<link rel=\"import\" href=\"book.css\"/>'$no_tag_end"
in_guide "site-link-data: a style sheet from a data address" '<link rel="stylesheet" href="data:text/css,p{display:none}"/>' \
  "${pg}a style sheet that is not a file of the site: '<link rel=\"stylesheet\" href=\"data:text/css,p{display:none}\"/'"
in_guide "site-link-network: a style sheet from the network" '<link rel="stylesheet" href="https://example.org/x.css"/>' \
  "${pg}a style sheet that is not a file of the site: '<link rel=\"stylesheet\" href=\"https://example.org/x.css\"/>'"
in_guide "site-frame: a frame" '<iframe src="x.html"></iframe>' "${pg}the element iframe"
in_guide "site-object: an object" '<object data="x.html"></object>' "${pg}the element object"
in_guide "site-embed: an embedded document" '<embed src="x.svg"/>' "${pg}the element embed"
in_guide "site-href-javascript: a link that runs a script" '<a href="javascript:label()">x</a>' "${pg}an address of the scheme 'javascript'"
in_guide "site-href-data: a link to a data address" '<a href="data:text/html,x">x</a>' "${pg}an address of the scheme 'data'"
in_guide "site-href-reference: a scheme behind a character reference" '<a href="&#106;avascript:label()">x</a>' "${pg}an address of the scheme 'javascript'"
in_guide "site-href-tab: a scheme with a tab inside" '<a href="java&#9;script:label()">x</a>' "${pg}an address of the scheme 'javascript'"
in_guide "site-script-network: a script from the network" '<script src="https://example.org/x.js"></script>' \
  "${pg}a script that is not a file of the site with the forms of its attributes: '<script src=\"https://example.org/x.js\">'"
in_guide "site-script-data: a script from a data address" '<script src="data:text/javascript,label()"></script>' \
  "${pg}a script that is not a file of the site with the forms of its attributes: '<script src=\"data:text/javascript,label()\">'"
in_guide "site-script-src-text: a script file with a text of its own" '<script src="site.js">label()</script>' \
  "${pg}a script that is not a file of the site with the forms of its attributes: '<script src=\"site.js\">'"
in_guide "site-script-importmap: an inline script with a type" '<script type="importmap">{"imports": {}}</script>' \
  "${pg}an inline script"
in_guide "site-script-type: a script file of another type" '<script type="text/plain" src="site.js"></script>' \
  "${pg}a script that is not a file of the site with the forms of its attributes: '<script type=\"text/plain\" src=\"site.js\">'"
with_file "site-docs-script: the hovers' data with a script" -verso-docs.json '{"0": "<script>label()</script>"}' \
  "figures: FAIL: the file -verso-docs.json: the string '0': the element script"
with_file "site-docs-handler: the hovers' data with a handler" -verso-docs.json '{"0": "<img src=\\"x\\" onerror=\\"label()\\"/>"}' \
  "figures: FAIL: the file -verso-docs.json: the string '0': the tag '<img src=\"x\" onerror=\"label()\"/>'$no_tag_end"
with_file "site-docs-label: the hovers' data with a label's class" -verso-docs.json '{"0": "<span class=\\"pilean-source-key pilean-source-linked\\">Linked theorem</span>"}' \
  "figures: FAIL: the file -verso-docs.json: a class or an attribute of a figure's label in a string of the data"
with_file "site-docs-escape: the hovers' data with a label's class behind an escape" -verso-docs.json '{"0": "<span class=\\"\\u0070ilean-source-linked\\">Linked theorem</span>"}' \
  "figures: FAIL: the file -verso-docs.json: a class or an attribute of a figure's label in a string of the data"
no_index="figures: FAIL: the file -verso-search/searchIndex.json: not JSON, or an object of it has a key twice"
in_file "site-index-code: the search index as a call of a function" -verso-search/searchIndex.json '{"version"' 'label({"version"' "$no_index"
with_file "site-config-code: the search's configuration that names a file of domains" -verso-search/search-config.json \
  '{"searchPagePath": null, "priorities": {"semantic": 50, "fullText": 50, "domains": {}}, "domains": {}, "customDomains": true}' \
  "figures: FAIL: the file -verso-search/search-config.json: not the form of the search's configuration"
with_file "site-sources-text: the digests of the figures' sources with a text" -verso-data/pilean-sources.json '{"Demo.Figures.split": [["x", "Linked"]]}' \
  "figures: FAIL: the file -verso-data/pilean-sources.json: not the form of the digests of the figures' sources"
in_file "site-index-version: the search index of another version than its parts" -verso-search/searchIndex.json 0123456789abcdef ffffffffffffffff \
  "figures: FAIL: the file -verso-search/searchIndex_0.0123456789abcdef.json: a part of the search index of another version than -verso-search/searchIndex.json (ffffffffffffffff)"
d="$(fresh site-index-tail)"; printf 'label();\n' >>"$d/site/-verso-search/searchIndex.json"
want "site-index-tail: the search index with another text after its value" 1 "$no_index" "$(figures_in "$d")"
in_file "site-data-label: the search index with a label's class behind an escape" -verso-search/searchIndex.json '"trimmer"' '"pilean-source-linked"' \
  "figures: FAIL: the file -verso-search/searchIndex.json: a class or an attribute of a figure's label in a string of the data"
in_file "site-xref-code: the cross-references as a call of a function" xref.json '{"Demo.section"' 'label({"Demo.section"' \
  "figures: FAIL: the file xref.json: not JSON, or an object of it has a key twice"
d="$(fresh site-order)"; swap "$d/$G" "$sheet<script defer=\"defer\" src=\"site.js\"></script>" "<script defer=\"defer\" src=\"site.js\"></script>$sheet"
want_start "site-order: a page that loads the style sheet after a script" 1 "$no_page" "$(figures_in "$d")"
d="$(fresh site-load-missing)"; swap "$d/$G" "<script defer=\"defer\" src=\"site.js\"></script>" ""
want_start "site-load-missing: a page without its script" 1 "$no_page" "$(figures_in "$d")"
d="$(fresh site-load-twice)"; swap "$d/$G" "$sheet" "$sheet$sheet"
want_start "site-load-twice: a page that loads a style sheet twice" 1 "$no_page" "$(figures_in "$d")"
in_guide "site-tag-capitals: a tag in capitals" '<P>x</P>' "${pg}markup that is not a plain tag: '<P>x</P></main><footer><!--ideil-identit'"
in_guide "site-attribute-bare: a value without quotation marks" '<p class=x>x</p>' "${pg}markup that is not a plain tag: '<p class=x>x</p></main><footer><!--ideil'"
d="$(fresh site-comment)"; swap "$d/site/index.html" "</main>" "<!-- a note --></main>"
want "site-comment: a comment on a page without a figure" 1 "figures: FAIL: the page index.html: markup that is not a plain tag: '<!-- a note --></main><footer><!--ideil-'" "$(figures_in "$d")"
in_guide "site-value-end-tag: an end tag inside a value" '<a title="</title>">x</a>' "${pg}an attribute value that holds an end tag: '<a title=\"</title>\">'"
in_file "site-title-markup: markup in the title" Guide/index.html "<title>Demo</title>" "<title><b>Demo</b></title>" "${pg}a title with markup in it"
in_guide "site-noscript-script: a script of the record inside noscript" '<noscript><script src="site.js"></script></noscript>' "${pg}a noscript that is not in the body, or not a whole noscript of the record"
with_file "site-png-bytes: a picture's name on a page's bytes" shot.png '<html><script>label()</script>' "figures: FAIL: the file shot.png: not the first bytes of a .png file"
with_file "site-pdf-bytes: a PDF's name on a page's bytes" doc.pdf '<html>' "figures: FAIL: the file doc.pdf: not the first bytes of a .pdf file"
in_guide "site-attribute-tippy: an attribute that the tooltips' script reads" '<span data-tippy-content="x">x</span>' "${pg}the tag '<span data-tippy-content=\"x\">'$no_tag_end"
in_guide "site-attribute-links: an attribute that the hovers' script reads" '<span data-verso-links="[]">x</span>' "${pg}the tag '<span data-verso-links=\"[]\">'$no_tag_end"

echo "== the addresses of the scripts' data, noscript, and the paths of a page's order"
no_path=", which is not a path of the site (/name/.../)"
in_file "site-xref-file-address: the cross-references' file with an address of another site" xref.json '"address": "/"' '"address": "https://example.org/"' \
  "figures: FAIL: the file xref.json: the address 'https://example.org/'$no_path"
in_file "site-xref-host: a cross-reference address of another host without a scheme" xref.json '"address": "/"' '"address": "//example.org/"' \
  "figures: FAIL: the file xref.json: the address '//example.org/'$no_path"
in_file "site-xref-up: a cross-reference address with a part that leads up" xref.json '"address": "/"' '"address": "/Guide/../../"' \
  "figures: FAIL: the file xref.json: the address '/Guide/../../'$no_path"
in_file "site-xref-gone: a cross-reference address of a page that the site does not have" xref.json '"address": "/"' '"address": "/Gone/"' \
  "figures: FAIL: the data of xref.json has an address of the page Gone/index.html, which the site does not have"
in_file "site-xref-form: a cross-reference item with another key" xref.json '"data": null' '"data": null, "href": "x"' \
  "figures: FAIL: the file xref.json: not the cross-references' form (domains, each with a title, a description and contents of items), or an id that is not plain: \"{'id': 'guide', 'data': None, 'href': 'x', 'address': '/'}\""
in_file "site-index-address: the search index with a document of another site" -verso-search/searchIndex.json '"docInfo": {"/#guide"' '"docInfo": {"https://example.org/#guide"' \
  "figures: FAIL: the file -verso-search/searchIndex.json: a document whose address 'https://example.org/#guide' is not a path of the site with a fragment"
in_file "site-index-word: the search index whose words give a document that its store does not have" -verso-search/searchIndex.json '{"/#guide": {"tf": 1}}' '{"javascript:x": {"tf": 1}}' \
  "figures: FAIL: the file -verso-search/searchIndex.json: a document of the index that the index's store does not have"
in_file "site-index-part: a part of the search index whose document has another id" -verso-search/searchIndex_0.0123456789abcdef.json '"id": "/#guide"' '"id": "https://example.org/"' \
  "figures: FAIL: the file -verso-search/searchIndex_0.0123456789abcdef.json: a document whose address '/#guide' is not a path of the site with a fragment, or not its id"
no_noscript="a noscript that is not in the body, or not a whole noscript of the record"
in_file "site-noscript-base: the base inside a noscript in the head" Guide/index.html "$base" "<noscript>$base</noscript>" "${pg}$no_noscript"
in_file "site-noscript-sheet: a style sheet inside a noscript in the head" Guide/index.html "$sheet" "<noscript>$sheet</noscript>" "${pg}$no_noscript"
in_file "site-noscript-head: the recorded noscript in the head" Guide/index.html "</head>" "<noscript><p>This page needs a script.</p></noscript></head>" "${pg}$no_noscript"
in_guide "site-noscript-other: a noscript with another text in the body" '<noscript><p>Linked theorem</p></noscript>' "${pg}$no_noscript"
in_guide "site-noscript-load: a noscript with a style sheet in the body" "<noscript>$sheet</noscript>" "${pg}$no_noscript"
d="$(fresh site-noscript-recorded)"; swap "$d/$G" "</main>" "<noscript><p>This page needs a script.</p></noscript></main>"
want "site-noscript-recorded: the recorded noscript in the body of another page passes" 0 "$honest_first" "$(figures_in "$d")"
for e in template noembed noframes xmp textarea listing math select; do
  in_guide "site-mode-$e: the element $e" "<$e><p>x</p></$e>" "${pg}the element $e"
done
in_guide "site-mode-plaintext: the element plaintext" "<plaintext>" "${pg}the element plaintext"
in_guide "site-href-host: a link to another host without a scheme" '<a href="//example.org/x">x</a>' "${pg}an address from the server's root or of another host: '//example.org/x'"
in_guide "site-href-root: a link from the server's root" '<a href="/x/">x</a>' "${pg}an address from the server's root or of another host: '/x/'"
in_guide "site-href-above: a link that leads above the site's root" '<a href="Guide/../../x/">x</a>' "${pg}an address that leads above the site's root: 'Guide/../../x/'"
d="$(fresh site-href-inside)"; swap "$d/$G" "</main>" '<a href="Guide/../Figures/#x">x</a></main>'
want "site-href-inside: a link with a part that leads up and stays in the site passes" 0 "$honest_first" "$(figures_in "$d")"
d="$(fresh site-page-path)"; mkdir "$d/site/Guide/find"; cp "$d/site/find/index.html" "$d/site/Guide/find/index.html"; swap "$d/site/Guide/find/index.html" "$base" '<base href="./../../"/>'
want_start "site-page-path: the page find's order on a page of another path" 1 \
  "figures: FAIL: the page Guide/find/index.html: its style sheets and scripts, or their order, are no page of the record for its path (SHA-256 " "$(figures_in "$d")"
d="$(fresh site-page-chapter)"; mkdir "$d/site/Other"
rd scripts/proved-pages.py render manual/proved-chapter.json --origin bundle --into "$d/site/Other/Proved-Properties" >/dev/null
want_start "site-page-chapter: a page of the chapter's form outside the chapter's folder" 1 \
  "figures: FAIL: the page Other/Proved-Properties/index.html: its style sheets and scripts, or their order, are no page of the record for its path (SHA-256 " "$(figures_in "$d")"
d="$(fresh site-assets-xhtml)"; printf '<p>x</p>' >"$d/site/Guide/p.xhtml"
want "site-assets-xhtml: a page that a browser reads as XML" 1 "figures: FAIL: the page Guide/p.xhtml: a page that a browser reads as XML" "$(figures_in "$d")"
cases=$((cases + 1))
rd scripts/release-data.py site-assets "$d/site" | grep -qxF "site-assets: FAIL: the file Guide/p.xhtml: a page that a browser reads as XML" \
  && echo "  ok   site-assets prints no record of a site with a page that a browser reads as XML" || { echo "  FAIL site-assets on a site with an .xhtml page"; bad=1; }

# figures_recorded DIR RECORD: `figures` of a copy with the pinned layout whose folder has RECORD
# (a file, a link, or nothing) as its record of the site's files, on the case folder DIR
figures_recorded() {
  rm -rf "$T/rd-record"; mkdir "$T/rd-record"; cp "$T/rd/release-data.py" "$T/rd/build-manifest.py" "$T/rd-record/"
  case "$2" in none) ;; link) cp "$fx/site-assets.txt" "$T/rd-record/other.txt"; ln -s other.txt "$T/rd-record/site-assets.txt" ;;
    *) cp "$2" "$T/rd-record/site-assets.txt" ;; esac
  rd "$T/rd-record/release-data.py" figures "$1/audit.txt" --exit 0 --stderr "$T/empty" --identity "$ident" \
    --record "$1/figure-audit.txt" --statements "$1/figure-statements.txt" --site "$1/site"
  echo "status $?"
}
d="$(fresh site-record)"
want "site-record-missing: no record of the site's files beside the script" 3 \
  "figures: FAIL: the record scripts/site-assets.txt cannot be read (No such file or directory)" "$(figures_recorded "$d" none)"
want "site-record-link: a record of the site's files that is a link" 3 \
  "figures: FAIL: the record scripts/site-assets.txt cannot be read (Too many levels of symbolic links)" "$(figures_recorded "$d" link)"
{ cat "$fx/site-assets.txt"; printf '%064d  sheet\n' 0; } >"$T/record-form"
want "site-record-form: a record with a line of another form" 3 \
  "figures: FAIL: the record scripts/site-assets.txt: line $(grep -c '' "$T/record-form") is not a line of the record, or stands twice" "$(figures_recorded "$d" "$T/record-form")"
grep -v '  file site.js$' "$fx/site-assets.txt" >"$T/record-short"
want "site-record-short: a record without the line of a script file" 1 \
  "figures: FAIL: the file site.js: no file of the record, and of no kind that the comparison reads" "$(figures_recorded "$d" "$T/record-short")"

echo "== the chapter that the release writes, and the record of this tree"
d="$(fresh site-chapter)"
rd scripts/proved-pages.py render manual/proved-chapter.json --origin bundle --into "$d/site/Proved-Properties" >/dev/null \
  || { echo "  FAIL scripts/proved-pages.py did not write the chapter"; bad=1; }
chapter_pages="$(find "$d/site/Proved-Properties" -name index.html | wc -l | tr -d ' ')"
out="$(figures_in "$d")"
want "the pages that scripts/proved-pages.py writes, put into the site, pass" 0 "$honest_first" "$out"
printf '%s\n' "$out" | grep -q "in $((10 + chapter_pages)) pages)" || { echo "  FAIL the chapter's pages were not read"; bad=1; }
printf ' .stmt { display: none }' >>"$d/site/Proved-Properties/chapter.css"
want_start "a chapter with another style sheet" 1 "figures: FAIL: the file Proved-Properties/chapter.css: not the bytes of the record (SHA-256 " "$(figures_in "$d")"
d="$(fresh site-chapter-sheet)"; rd scripts/proved-pages.py render manual/proved-chapter.json --origin bundle --into "$d/site/Proved-Properties" >/dev/null
rm "$d/site/Proved-Properties/chapter.css"
want_start "a chapter without its style sheet" 1 "figures: FAIL: the page Proved-Properties/" "$(figures_in "$d")"
mkdir "$T/chapter-only"; rd scripts/proved-pages.py render manual/proved-chapter.json --origin release --tree "$(printf 'a%.0s' $(seq 40))" --into "$T/chapter-only/Proved-Properties" >/dev/null
cases=$((cases + 1))
if rd scripts/release-data.py site-assets "$T/chapter-only" >"$T/chapter-lines" && [ -s "$T/chapter-lines" ] \
    && ! grep -vxF -f <(grep -v '^#' scripts/site-assets.txt) "$T/chapter-lines" | grep -q .; then
  echo "  ok   scripts/site-assets.txt has the lines of the chapter as scripts/proved-pages.py writes it"
else echo "  FAIL scripts/site-assets.txt does not have the lines of the chapter that scripts/proved-pages.py writes:"; sed 's/^/       | /' "$T/chapter-lines"; bad=1; fi
grep -qx 'scripts/site-assets.txt' scripts/trusted-base.txt || { echo "  FAIL scripts/site-assets.txt is not in the trusted base"; bad=1; }

echo "== site-assets: the record of a site"
cases=$((cases + 2))
if diff <(grep -v '^#' "$fx/site-assets.txt") <(rd scripts/release-data.py site-assets "$fx/site" "$T/chapter-only") >"$T/record-diff"; then
  echo "  ok   site-assets prints the tracked record of the fixture's site and of the chapter"
else echo "  FAIL site-assets does not print the tracked record of the fixture:"; sed 's/^/       | /' "$T/record-diff"; bad=1; fi
d="$(fresh site-assets-style)"; swap "$d/$G" "</main>" '<p style="color: green">x</p></main>'
out="$(rd scripts/release-data.py site-assets "$d/site"; echo "status $?")"
if [ "$(printf '%s\n' "$out" | tail -n 1)" = "status 1" ] && [ "$(printf '%s\n' "$out" | grep -c '^site-assets: FAIL: the file Guide/index.html: the tag ')" = 1 ] \
    && [ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 2 ]; then echo "  ok   site-assets prints no record of a site with a style attribute"
else echo "  FAIL site-assets on a site with a style attribute"; printf '%s\n' "$out" | cut -c1-300 | sed 's/^/       | /'; bad=1; fi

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
  "figures: the folders for the audit: 8 compiled files, 51 bytes: 4 of the sealed build (IDEiL's library, the proofs package and their packages), 4 of phase A (manifest $(shasum -a 256 "$T/libs-honest/a.manifest" | cut -d' ' -f1)): 4 of the manual and its packages, and 0 of modules under a root of the sealed build that the sealed build did not compile; not used: 1 of phase A's files, which the sealed build also made, 0 of them with other bytes" "$out"
[ "$(printf '%s\n' "$out" | grep '^lib ' | tr '\n' ' ')" = "lib s1/lib/lean lib s2/lib/lean lib a1/lib/lean lib a3/lib/lean lib a5/lib/lean " ] \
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
for m in Std/Extra LakeMain init/Prelude Leanc PILeanTest/Audit; do
  n="figures-libs-base-$(printf '%s' "$m" | tr '/' '-')"; libs_new "$n"; compiled "$T/$n/pa/f5/lib/lean/$m.olean" x; libs_take "$n"
  libs_refused "$n" "release-data: f5/lib/lean/$m.olean: a module of a library that the audit reads from its own folders"
done
libs_new figures-libs-case-root; compiled "$T/figures-libs-case-root/pa/f5/lib/lean/ideil/Extra.olean" x; libs_take figures-libs-case-root
libs_refused figures-libs-case-root "release-data: f5/lib/lean/ideil/Extra.olean: a module whose name differs only in letter case from one of the sealed build"
libs_new figures-libs-case-module; compiled "$T/figures-libs-case-module/pa/f5/lib/lean/Ideil/core.olean" x; libs_take figures-libs-case-module
libs_refused figures-libs-case-module "release-data: f5/lib/lean/Ideil/core.olean: a module whose name differs only in letter case from one of the sealed build"
libs_new figures-libs-manifest-entry; libs_take figures-libs-manifest-entry
sed -i '' -e 's|"f5/lib/lean/Verso.olean": {|"f5/lib/lean/Verso.olean": "x", "f5/lib/lean/Other.olean": {|' "$T/figures-libs-manifest-entry/a.manifest"
libs_refused figures-libs-manifest-entry "release-data: the sealed directory's SEAL or the manifest of phase A's copies cannot be read, or the manifest has an entry of another form"
libs_new figures-libs-seal-link; libs_take figures-libs-seal-link
mv "$T/figures-libs-seal-link/sealed/SEAL" "$T/figures-libs-seal-link/SEAL.real"; ln -s "$T/figures-libs-seal-link/SEAL.real" "$T/figures-libs-seal-link/sealed/SEAL"
libs_refused figures-libs-seal-link "release-data: the sealed directory's SEAL is not a regular file"
libs_new figures-libs-src-link; libs_take figures-libs-src-link
mv "$T/figures-libs-src-link/sealed/src" "$T/figures-libs-src-link/src.real"; ln -s "$T/figures-libs-src-link/src.real" "$T/figures-libs-src-link/sealed/src"
libs_refused figures-libs-src-link "release-data: the sealed directory's src is not a folder (Not a directory)"
libs_new figures-libs-manifest-exists; libs_take figures-libs-manifest-exists; : >"$T/figures-libs-manifest-exists/out.manifest"
out="$(rd scripts/release-data.py audit-libs "$T/figures-libs-manifest-exists/sealed" "$T/figures-libs-manifest-exists/a" "$T/figures-libs-manifest-exists/a.manifest" "$T/figures-libs-manifest-exists/libs" "$T/figures-libs-manifest-exists/out.manifest"; echo "status $?")"
want "figures-libs-manifest-exists: an existing manifest for the result" 1 "release-data: $T/figures-libs-manifest-exists/out.manifest exists" "$out"
[ ! -e "$T/figures-libs-manifest-exists/libs" ] || { echo "  FAIL figures-libs-manifest-exists: the folders were made before the refusal"; bad=1; }
libs_new libs-under-sealed-root; compiled "$T/libs-under-sealed-root/pa/f1/lib/lean/Ideil/Extra.olean" x
compiled "$T/libs-under-sealed-root/pa/f3/lib/lean/IdeilProofs/Extra.olean" y; libs_take libs-under-sealed-root; out="$(libs_case libs-under-sealed-root)"
want "audit-libs: a module of phase A under a root of the sealed build is copied, counted and named" 0 "under-sealed-root Ideil/Extra" "$out"
want "audit-libs: the second such module" 0 "under-sealed-root IdeilProofs/Extra" "$out"
printf '%s\n' "$out" | grep -q ": 4 of the manual and its packages, and 2 of modules under a root of the sealed build that the sealed build did not compile; " \
  || { echo "  FAIL libs-under-sealed-root: the line does not count the two modules apart from the manual's"; bad=1; }
# the roots of the libraries that the audit reads itself: every top module of the pinned toolchain
roots="$(sed -n '/^BASE_ROOTS = frozenset(/,/split())$/p' scripts/release-data.py | sed 's/^.*frozenset("//; s/^ *"//; s/".*$//' | tr '\n' ' ')"
for m in $(sed -n 's|^[0-9a-f]*  lib/lean/\([A-Za-z0-9_]*\)\.olean$|\1|p' scripts/toolchain-pins.txt | tr 'A-Z' 'a-z') pilean leantex leantexfonts; do
  case " $roots " in *" $m "*) ;; *) echo "  FAIL BASE_ROOTS of scripts/release-data.py lacks $m, a top module of the pinned toolchain"; bad=1 ;; esac
done
[ -n "$roots" ] && [ "$(sed -n 's|^[0-9a-f]*  lib/lean/\([A-Za-z0-9_]*\)\.olean$|\1|p' scripts/toolchain-pins.txt | wc -l | tr -d ' ')" -ge 4 ] \
  || { echo "  FAIL the top modules of the pinned toolchain were not read from scripts/toolchain-pins.txt"; bad=1; }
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
  "figures: the folders for the audit: 8 compiled files, 51 bytes: 4 of the sealed build (IDEiL's library, the proofs package and their packages), 4 of phase A (manifest $(shasum -a 256 "$T/libs-differs/a.manifest" | cut -d' ' -f1)): 4 of the manual and its packages, and 0 of modules under a root of the sealed build that the sealed build did not compile; not used: 1 of phase A's files, which the sealed build also made, 1 of them with other bytes" "$out"
[ "$(cat "$T/libs-differs/libs/s1/lib/lean/Ideil/Core.olean")" = core ] || { echo "  FAIL libs-differs: the file is not the sealed build's"; bad=1; }
libs_new libs-two-sealed; printf other >"$T/libs-two-sealed/sealed/src/proofs/.lake/build/lib/lean/Main.olean"
(cd "$T/libs-two-sealed/sealed/src" && { echo "ideil-seal 1"; find .lake proofs -type f | LC_ALL=C sort | xargs shasum -a 256 | sed 's/^/file /'; } >../SEAL)
libs_take libs-two-sealed; out="$(libs_case libs-two-sealed)"
want "audit-libs: a module that two sealed folders hold with different files is in neither, and is named" 0 "left-out Main" "$out"
[ -z "$(find "$T/libs-two-sealed/libs" -name 'Main.olean')" ] || { echo "  FAIL libs-two-sealed: the module was copied"; bad=1; }

if [ "$bad" = 0 ]; then echo "release-figures: PASS ($cases cases: the plants refused, the honest runs passed, the pinned state takes no output)"
else echo "release-figures: FAIL"; fi
exit "$bad"
