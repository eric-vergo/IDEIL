#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The manual's step of a release, run where a release runs it: in phase A's sandbox
# (scripts/phase-a.sb; docs/design/proofs-package.md, "The release in three phases"), which lets a
# step write only phase A's own tree and read only that tree, the toolchains and the system.
#   bash tests/build/phase_a_manual.sh
# It runs `scripts/release-build.sh --bundle --no-books --no-generator --phase-a-only`: phase A of
# a bundle of this checkout (the art, then the manual) in phase A's own copy of the checkout,
# without the built site, so the whole of scripts/docs-build.sh runs in the sandbox: the build on
# the cloned build folders, the generation, and every check of the site. PILean's audit of the
# figures cannot run in a sandbox, so there the site's figures are compared with the audit's
# tracked record (manual/figure-audit.txt). A step of the manual's build that writes outside
# phase A's tree (a scratch folder in /tmp), or reads a file outside it (the checkout the build
# folders came from), fails there, and so fails this check. Then the step's log must show that the
# site was generated, that the figures were compared with the record (and the lines name the
# record), and that docs-build passed; and the release's own output must say that the audit did not
# run, with the digest of the record.
# Nothing is sealed or assembled, no output folder is made, and the checkout is not written; the
# run's log folder (in the account's temporary folder) is removed at the end of a pass and named
# after a failure. It builds what the checkout's build folders lack, so it is a heavy run after a
# change of the sources: scripts/qa.sh runs it after its manual stage, scripts/gate.sh with
# --manual, scripts/accept.sh before the bundles.
# Exit status: 0 when phase A passed and the log shows the three lines, 1 otherwise.
# Shell, not Lean: it starts the release script and reads its log.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
[ "$(uname -s)" = Darwin ] || { echo "phase-a-manual: SKIP (the sandbox is macOS's)"; exit 0; }
out="$(bash scripts/release-build.sh --bundle --no-books --no-generator --phase-a-only 2>&1)"; rc=$?
printf '%s\n' "$out" | tail -n 45
logs="$(printf '%s\n' "$out" | sed -n 's/^release-build: logs  *//p' | tail -n 1)"
# the log folder is the release's own: <the account's temporary folder>/ideil-release.<six characters>/logs
case "$logs" in "$(getconf DARWIN_USER_TEMP_DIR | sed 's|/$||')"/ideil-release.??????/logs|/private"$(getconf DARWIN_USER_TEMP_DIR | sed 's|/$||')"/ideil-release.??????/logs) ;; *) logs="" ;; esac
if [ "$rc" != 0 ] || [ "$(printf '%s\n' "$out" | tail -n 1 | cut -c1-28)" != "release-build: PHASE A PASS " ]; then
  echo "phase-a-manual: FAIL (phase A did not pass; exit $rc)"; exit 1
fi
[ -n "$logs" ] && [ -f "$logs/a-docs.log" ] || { echo "phase-a-manual: FAIL (no log of the manual's step)"; exit 1; }
bad=0
grep -q '^== ideil-manual --output _out' "$logs/a-docs.log" || { echo "phase-a-manual: the site was not generated in the sandbox"; bad=1; }
grep -q '^   figure audit: not run (this build is in a sandbox' "$logs/a-docs.log" && grep -Eq '^   figures of the manifest: [0-9]+, each with the label that manual/figure-audit.txt records$' "$logs/a-docs.log" \
  || { echo "phase-a-manual: the site's figures were not compared with the audit's record in the sandbox"; bad=1; }
grep -q 'each as the record manual/figure-audit.txt gives it$' "$logs/a-docs.log" || { echo "phase-a-manual: the pages' line does not name the record as its source"; bad=1; }
printf '%s\n' "$out" | grep -qxF "   figures: audit not run in this build; compared with manual/figure-audit.txt $(shasum -a 256 manual/figure-audit.txt | cut -d' ' -f1)" \
  || { echo "phase-a-manual: the release's output does not say that the audit did not run, with the record's digest"; bad=1; }
grep -q '^docs-build: PASS ' "$logs/a-docs.log" || { echo "phase-a-manual: docs-build did not pass in the sandbox"; bad=1; }
if [ "$bad" != 0 ]; then echo "phase-a-manual: FAIL (the step's log: $logs/a-docs.log)"; exit 1; fi
rm -rf "${logs%/logs}"
echo "phase-a-manual: PASS"
