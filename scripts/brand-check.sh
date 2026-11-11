#!/usr/bin/env bash
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
# Brand gate: the product is "IDEiL" in everything a person reads. Exits 0 iff no tracked
# text file (git ls-files; binaries skipped) has
#   1. the token IDEIL (word-bounded, case-sensitive), except
#        - an environment variable: IDEIL_* (the `_` makes it another word) and IDEIL=… (the terminal's IDEIL=1);
#        - the repository directory and the worktrees: …Github/IDEIL, …-Github-IDEIL (scratch paths), IDEIL-wt…;
#   2. a misspelling: any other capitalisation of the word (IDEil, IdEiL, IDEIl, …); `ideil` (the binaries,
#      directories, C symbols) and `IDEiL` are fine; `Ideil` only as a Lean name: followed by `.` or `/`,
#      inside a `code span` or a "string", or on a namespace / end / open / import / section / lean_lib line;
#   unless the file, or the occurrence, is allowed by scripts/brand-allow.txt:
#        <glob>                 # reason          the whole file (historical documents)
#        <glob> @@ <perl regex> # reason          occurrences inside a match of the regex on that line
#      (globs: `**` any path, `*` / `?` within one path segment, `[…]` a class; one comment per entry).
# Prints every offending occurrence as file:line: problem: text, then one PASS / FAIL line.
#   bash scripts/brand-check.sh             check this repository (BRAND_ROOT=<dir> checks another work tree)
#   bash scripts/brand-check.sh --selftest  run the gate on a temporary repository of allowed / forbidden cases
# Exit status: 0 on PASS, 1 on FAIL (or a missing allow list), 2 on an unknown argument.
# Shell, not Lean: it is a gate that must run without building anything, a pipe from git grep into
# one perl program.
set -u
here="$(cd "$(dirname "$0")" && pwd)"

check() {  # check <root>: the gate itself
  local root="$1" allow="$1/scripts/brand-allow.txt"
  [ -f "$allow" ] || { echo "brand-check: FAIL (no $allow)"; return 1; }
  local files; files="$(git -C "$root" ls-files | wc -l | tr -d ' ')"
  git -C "$root" grep -I -n -z -i -w -e ideil | perl -e '
    use strict; use warnings;
    my ($allowf, $nfiles) = @ARGV;
    my (@whole, @part);
    sub globre {
      my $g = shift; my $r = "";
      while (length $g) {
        if ($g =~ s/^\*\*//) { $r .= ".*" } elsif ($g =~ s/^\*//) { $r .= "[^/]*" }
        elsif ($g =~ s/^\?//) { $r .= "[^/]" } elsif ($g =~ s/^(\[[^\]]*\])//) { $r .= $1 }
        else { $g =~ s/^(.)//s; $r .= quotemeta $1 }
      }
      return qr/^$r$/;
    }
    open my $af, "<", $allowf or die "brand-check: cannot read $allowf\n";
    while (my $l = <$af>) {
      chomp $l; next if $l =~ /^\s*(#|$)/;
      $l =~ s/\s+#\s.*$//; $l =~ s/^\s+|\s+$//g;
      my ($g, $re) = split /\s+@@\s+/, $l, 2;
      if (defined $re) { push @part, [globre($g), qr/$re/] } else { push @whole, globre($g) }
    }
    my ($bad, %badfiles, $seen) = (0);
    local $/ = "\n";
    LINE: while (my $rec = <STDIN>) {
      chomp $rec;
      my ($file, $ln, $text) = split /\0/, $rec, 3;
      next unless defined $text;
      for my $w (@whole) { next LINE if $file =~ $w }
      my @spans;
      for my $p (@part) {
        next unless $file =~ $p->[0];
        while ($text =~ /$p->[1]/g) { push @spans, [$-[0], $+[0]]; pos($text) = $+[0] + ($+[0] == $-[0]) }
      }
      $seen++;
      while ($text =~ /(?<![A-Za-z0-9_])([Ii][Dd][Ee][Ii][Ll])(?![A-Za-z0-9_])/g) {
        my ($w, $s, $e) = ($1, $-[1], $+[1]);
        next if $w eq "IDEiL" || $w eq "ideil";
        next if grep { $s >= $_->[0] && $e <= $_->[1] } @spans;
        my ($pre, $suf) = (substr($text, 0, $s), substr($text, $e));
        my $why;
        if ($w eq "IDEIL") {
          next if $suf =~ /^(=|-wt)/ || $pre =~ /(Git[Hh]ub\/|-Git[Hh]ub-)$/;
          $why = "IDEIL (the product is IDEiL)";
        } elsif ($w eq "Ideil") {
          my $ticks = () = $pre =~ /`/g; my $quotes = () = $pre =~ /"/g;
          next if $suf =~ m{^[./]} || $ticks % 2 || $quotes % 2
            || $text =~ /^\s*(namespace|end|open|import|section|lean_lib)\b/;
          $why = "Ideil outside a Lean name (the product is IDEiL)";
        } else {
          $why = "misspelt brand $w (the product is IDEiL)";
        }
        (my $t = $text) =~ s/^\s+//; $t = substr($t, 0, 160);
        print "$file:$ln: $why: $t\n"; $bad++; $badfiles{$file} = 1;
      }
    }
    $seen //= 0;
    if ($bad) { printf "brand-check: FAIL (%d occurrences in %d files)\n", $bad, scalar keys %badfiles; exit 1 }
    print "brand-check: PASS ($nfiles tracked files, $seen candidate lines outside the allow list)\n"; exit 0;
  ' "$allow" "$files"
}

# selftest: build a temporary git repository of allowed and forbidden spellings (an allow list, a
# binary and an untracked file among them), run `check` on it and compare the flagged lines with the
# expected set. Prints PASS or FAIL (with the difference) and returns 0 or 1; the repository is
# removed.
selftest() {
  local t; t="$(mktemp -d /tmp/ideil-brand.XXXXXX)" || exit 2
  mkdir -p "$t/scripts" "$t/hist" "$t/src"
  cat > "$t/scripts/brand-allow.txt" <<'EOF'
# self-test allow list
scripts/brand-allow.txt     # this list
hist/**                     # historical: whole files
src/Line.lean @@ "IDEIL"    # the IDEIL=1 variable as a string
EOF
  cat > "$t/ok.md" <<'EOF'
IDEiL is the product; the binaries are ideil, ideil-gui and ideil-engine.
Settings: `IDEIL_CONFIG=off`, the terminal sets IDEIL=1.
cd /Users/eric/Github/IDEIL && git worktree add ../IDEIL-wt-a2
scratch: /private/tmp/claude-501/-Users-eric-Github-IDEIL/abc
The module `Ideil.UI.State` lives in Ideil/UI/State.lean; `Ideil` is the namespace.
The icon is mac/IDEiL.icns, drawn through IDEiL.iconset.
EOF
  cat > "$t/src/Ok.lean" <<'EOF'
import Ideil
namespace Ideil
open Ideil IdeilGui
def crumbs := " Ideil › UI ›"
end Ideil
EOF
  printf '%s\n' 'def env := ("IDEIL", "1")' '-- IDEIL here is prose' > "$t/src/Line.lean"
  printf '%s\n' 'Once /Applications/IDEIL.app.' 'IDEil' > "$t/hist/old.md"
  cat > "$t/bad.md" <<'EOF'
Welcome to IDEIL.
open /Applications/IDEIL.app
the process Contents/MacOS/IDEIL
IDEil
IdEiL
IDEIl
Ideil is an IDE.
Ideil's editor
the icon mac/IDEIL.icns
EOF
  printf 'IDEIL\0binary' > "$t/blob.bin"
  echo "IDEIL untracked" > "$t/untracked.md"
  git -C "$t" init -q && git -C "$t" add scripts hist src ok.md bad.md blob.bin
  local out; out="$(check "$t")"; local code=$?
  local got; got="$(printf '%s\n' "$out" | grep -v '^brand-check:' | cut -d: -f1,2 | sort | tr '\n' ' ')"
  local want="bad.md:1 bad.md:2 bad.md:3 bad.md:4 bad.md:5 bad.md:6 bad.md:7 bad.md:8 bad.md:9 src/Line.lean:2 "
  rm -rf "$t"
  if [ "$code" -eq 1 ] && [ "$got" = "$want" ]; then
    echo "brand-check selftest: PASS (10 forbidden found; allowed cases, allow list, binary, untracked passed)"; return 0
  fi
  printf '%s\n' "$out"
  echo "brand-check selftest: FAIL (exit $code; flagged: $got; expected: $want)"; return 1
}

case "${1:-}" in
  --selftest) selftest ;;
  -h|--help) sed -n '5,22p' "$0" ;;
  "") check "$(cd "${BRAND_ROOT:-$here/..}" && pwd)" ;;
  *) echo "brand-check: unknown argument $1" >&2; exit 2 ;;
esac
