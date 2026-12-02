#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Build-time generator for Ideil/Core/CaseFold.lean: Unicode simple case folding.

    python3 -I scripts/gen-casefold.py > Ideil/Core/CaseFold.lean
    python3 -I scripts/gen-casefold.py --check

Simple case folding is the C and S statuses of CaseFolding.txt: one character to one character.
It is derived per code point from Python's `unicodedata` data, which must be Unicode
UNICODE_VERSION (the version is recorded in the generated file's docstring; an interpreter with
other data is refused with exit status 2, so neither the table nor `--check` depends on which
python3 runs it): the full fold `c.casefold()` when it is one character, else, for a
character whose full fold is longer, the one-character lower case when there is one (status S,
for example U+1E9E and U+1F88). No locale-dependent (Turkic) folding: U+0130 and U+0131 stay as
they are. The folding is stored as runs `(first, last, stride, delta)`; the inverse (every source
of a folded character) as two parallel sorted arrays; the characters the fold changes although they
are lowercase (Unicode's `Lowercase` property, which smart case does not count as capitals) as
ranges. `--check` exits 1 when the committed file
differs from what this script would write; the generator's own self-check runs on every call. A
developer tool, never shipped in the app. Python because it reads the interpreter's Unicode data
and writes text, and the standard library does that without a build step.
"""
import os
import sys
import unicodedata

# The Unicode version of the committed table; another interpreter's data would change the table.
UNICODE_VERSION = "15.0.0"

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Ideil", "Core",
                   "CaseFold.lean")


def simple_fold(c):
    """The simple case fold of the character `c` (a one-character string), or `c` itself when it
    has none.
    """
    f = c.casefold()
    if len(f) == 1:
        return f
    low = c.lower()
    if len(low) == 1 and low != c:
        return low
    return c


def mappings():
    """The sorted list of `(code point, folded code point)` for every character the fold changes."""
    rows = []
    for v in range(0x110000):
        if 0xD800 <= v <= 0xDFFF:
            continue
        f = ord(simple_fold(chr(v)))
        if f != v:
            rows.append((v, f))
    return rows


def lower_ranges(rows):
    """The ranges `(first, last)` of consecutive code points that the fold changes although they
    are lowercase (Unicode's `Lowercase` property, Python's `str.islower` of one character): final
    sigma, long s, the Greek symbol variants, the small Cherokee letters and the like.
    """
    out = []
    for c, _ in rows:
        if not chr(c).islower():
            continue
        if out and out[-1][1] == c - 1:
            out[-1] = (out[-1][0], c)
        else:
            out.append((c, c))
    return out


def runs(rows):
    """Compress sorted `rows` into runs `(first, last, stride, delta)`: consecutive rows whose code
    points differ by `stride` and whose folded code points differ from them by the same `delta`.
    """
    out = []
    i = 0
    while i < len(rows):
        c, f = rows[i]
        delta = f - c
        stride = 1
        last = c
        j = i + 1
        if j < len(rows) and rows[j][1] - rows[j][0] == delta:
            stride = rows[j][0] - c
        while j < len(rows) and rows[j][0] == last + stride and rows[j][1] - rows[j][0] == delta:
            last = rows[j][0]
            j += 1
        out.append((c, last, stride, delta))
        i = j
    return out


def self_check(rows):
    """Exit with a message unless the derived fold has the known special cases right."""
    fold = dict(rows)
    want = {
        0x212A: 0x6B, 0x17F: 0x73, 0x3C2: 0x3C3, 0x3D0: 0x3B2, 0x1E9E: 0xDF, 0x1F88: 0x1F80,
        0x1FBC: 0x1FB3, 0xAB70: 0x13A0, 0x13F8: 0x13F0, 0x41: 0x61, 0x3A3: 0x3C3, 0x410: 0x430,
        0x531: 0x561, 0x10A0: 0x2D00, 0x1C90: 0x10D0, 0xFF21: 0xFF41, 0x345: 0x3B9,
    }
    for c, f in want.items():
        if fold.get(c) != f:
            raise SystemExit("gen-casefold: U+%04X folds to %r, expected U+%04X"
                             % (c, fold.get(c), f))
    for c in (0xDF, 0x130, 0x131, 0x61, 0x149, 0x10D0, 0x13A0):
        if c in fold:
            raise SystemExit("gen-casefold: U+%04X must stay unfolded" % c)
    for c, f in rows:
        if f in fold:
            raise SystemExit("gen-casefold: U+%04X folds to U+%04X, itself folded" % (c, f))
    lowers = set()
    for first, last in lower_ranges(rows):
        lowers.update(range(first, last + 1))
    for c in (0x3C2, 0x17F, 0xB5, 0x3D0, 0x3D1, 0x3D5, 0x3D6, 0x3F0, 0x3F1, 0x3F5, 0x1E9B,
              0x1FBE, 0x345, 0xAB70, 0x13F8, 0x1C80):
        if c not in lowers:
            raise SystemExit("gen-casefold: U+%04X is lowercase and must not count as a capital"
                             % c)
    for c in (0x41, 0x3A3, 0x212A, 0x1E9E, 0x1F88, 0x1FBC, 0x13A0, 0x2160, 0x24B6, 0x1C5):
        if c in lowers:
            raise SystemExit("gen-casefold: U+%04X must count as a capital" % c)
    for first, last, stride, delta in runs(rows):
        for c in range(first, last + 1, stride):
            if fold.get(c) != c + delta:
                raise SystemExit("gen-casefold: run at U+%04X is wrong" % first)


def numbers(nums, per_line=10, indent="  "):
    """The Lean array-literal body for the integers `nums`, wrapped under 100 columns."""
    lines = []
    for k in range(0, len(nums), per_line):
        lines.append(indent + ", ".join(str(n) for n in nums[k:k + per_line]))
    return ",\n".join(lines)


def hexes(nums, per_line=8, indent="  "):
    """Like `numbers`, in hexadecimal."""
    lines = []
    for k in range(0, len(nums), per_line):
        lines.append(indent + ", ".join("0x%X" % n for n in nums[k:k + per_line]))
    return ",\n".join(lines)


HEADER = """\
/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Unicode simple case folding (generated; do not edit)

`python3 -I scripts/gen-casefold.py` generates this file from Unicode %s (the data of the Python
interpreter that ran it). `python3 -I scripts/gen-casefold.py --check` makes sure that this file is
current. The folding is the simple one, with the C and S statuses of `CaseFolding.txt`. Each
character maps to one character, so positions in a line do not change. Full foldings (`ß` to `ss`)
and the Turkic foldings (`İ`, `ı`) are not part of it.

The table holds %d mappings in %d runs `(first, last, stride, delta)`. Each `stride`-th code
point from `first` to `last` folds to its own value plus `delta`. `simpleFold` finds the run by a
binary search, and ASCII takes a fast path. `caseVariants` and `anyCaseVariant` read the inverse
table, sorted by folded character. `foldsLowercase` reads the %d ranges of the %d lowercase
characters that the fold changes. These are the `Lowercase` property of Unicode: final sigma, long
s, the Greek symbol variants and the small Cherokee letters. Smart case does not count them as
capitals.
-/

namespace Ideil.Core.CaseFold
"""


def generate():
    """The full text of the Lean source file."""
    rows = mappings()
    self_check(rows)
    rs = runs(rows)
    if len(rs) >= 1 << 15 or len(rows) >= 1 << 16:
        raise SystemExit("gen-casefold: the table outgrew the search fuel in CaseFold.lean")
    inv = sorted((f, c) for c, f in rows)
    lows = lower_ranges(rows)
    out = [HEADER % (unicodedata.unidata_version, len(rows), len(rs), len(lows),
                     sum(b - a + 1 for a, b in lows))]
    out.append("/-- The first code point of each run, in increasing order. -/")
    out.append("private def runFirst : Array Nat := #[\n%s]\n" % hexes([r[0] for r in rs]))
    out.append("/-- The last code point of each run. -/")
    out.append("private def runLast : Array Nat := #[\n%s]\n" % hexes([r[1] for r in rs]))
    out.append("/-- The distance between the code points of each run. -/")
    out.append("private def runStride : Array Nat := #[\n%s]\n" % numbers([r[2] for r in rs], 20))
    out.append("/-- What each run adds to a code point to fold it. -/")
    out.append("private def runDelta : Array Int := #[\n%s]\n" % numbers([r[3] for r in rs], 8))
    out.append("/-- The folded characters of the inverse table, in increasing order (one per source). -/")
    out.append("private def invTarget : Array Nat := #[\n%s]\n" % hexes([t for t, _ in inv], 10))
    out.append("/-- The source of each inverse entry, in increasing order for each folded character. -/")
    out.append("private def invSource : Array Nat := #[\n%s]\n" % hexes([s for _, s in inv], 10))
    out.append("/-- The first code point of each lowercase range that the fold changes, in order. -/")
    out.append("private def lowerFirst : Array Nat := #[\n%s]\n" % hexes([a for a, _ in lows]))
    out.append("/-- The last code point of each lowercase range that the fold changes. -/")
    out.append("private def lowerLast : Array Nat := #[\n%s]\n" % hexes([b for _, b in lows]))
    out.append("""\
/-- The number of characters that the folding changes. -/
def mappingCount : Nat := %d

/-- True if the fold changes `c` although `c` is a lowercase letter. These letters have the
`Lowercase` property of Unicode. Examples are `ς`, `ſ`, `ϐ`, `ϑ`, `ϕ`, `ϖ`, `ϰ`, `ϱ`, `ϵ`, `µ` and the
small Cherokee letters. The function does a linear scan of some ranges, without allocation. ASCII
takes a fast path. -/
def foldsLowercase (c : Char) : Bool := Id.run do
  let v := c.val.toNat
  if v < 0x80 then return false
  for i in [0:lowerFirst.size] do
    if lowerFirst[i]! ≤ v && v ≤ lowerLast[i]! then return true
  return false

/-- The number of runs of the folding table. -/
def runCount : Nat := runFirst.size

/-- The index of the last run whose first code point is at most `v` (`lo` if there is none). The
function does a binary search over `[lo, hi)`, and `fuel` limits the steps. -/
private def findRun (v : Nat) (lo hi : Nat) : Nat → Nat
  | 0 => lo
  | fuel + 1 =>
    if lo + 1 ≥ hi then lo
    else
      let mid := (lo + hi) / 2
      if runFirst[mid]! ≤ v then findRun v mid hi fuel else findRun v lo mid fuel

/-- The simple case fold of `c`. That is the one character that a case-insensitive match compares
in place of `c` and of each character with the same fold. The result is `c` itself when `c` has no
fold. ASCII takes a fast path. Other characters use a binary search of the run table, with no
allocation. -/
def simpleFold (c : Char) : Char :=
  let v := c.val.toNat
  if v < 0x80 then
    if 0x41 ≤ v && v ≤ 0x5A then Char.ofNat (v + 32) else c
  else
    let i := findRun v 0 runFirst.size 16
    if runFirst[i]! ≤ v && v ≤ runLast[i]! && (v - runFirst[i]!) %% runStride[i]! == 0 then
      Char.ofNat (v + runDelta[i]!).toNat
    else c

/-- The index of the first inverse entry whose folded character is at least `t`. The function
does a binary search over `[lo, hi)`, and `fuel` limits the steps. -/
private def invStart (t : Nat) (lo hi : Nat) : Nat → Nat
  | 0 => lo
  | fuel + 1 =>
    if lo ≥ hi then lo
    else
      let mid := (lo + hi) / 2
      if invTarget[mid]! < t then invStart t (mid + 1) hi fuel else invStart t lo mid fuel

/-- True if `p` holds for `c`, or for a character with the same fold as `c` (the fold itself
included). The function does not allocate. It is for a case-insensitive character class: `c` is in the class
when one of its case variants is in it. -/
def anyCaseVariant (p : Char → Bool) (c : Char) : Bool :=
  let f := simpleFold c
  if p c || p f then true
  else
    let t := f.val.toNat
    let rec go (i : Nat) : Nat → Bool
      | 0 => false
      | fuel + 1 =>
        if i < invTarget.size && invTarget[i]! == t then
          p (Char.ofNat invSource[i]!) || go (i + 1) fuel
        else false
    go (invStart t 0 invTarget.size 16) 64

/-- All characters with the same simple fold as `c`, with `c` included and without duplicates.
The order is `c` first, then its fold, then the other sources in code point order. -/
def caseVariants (c : Char) : Array Char := Id.run do
  let f := simpleFold c
  let t := f.val.toNat
  let mut out := #[c]
  if f != c then out := out.push f
  let mut i := invStart t 0 invTarget.size 16
  while i < invTarget.size && invTarget[i]! == t do
    let s := Char.ofNat invSource[i]!
    if s != c then out := out.push s
    i := i + 1
  return out

end Ideil.Core.CaseFold
""" % len(rows))
    return "\n".join(out)


def main(argv):
    """Command-line entry: write the Lean file to stdout, or with `--check` compare it with the
    committed one; returns the exit status (0 ok, 1 stale, 2 usage or an interpreter whose Unicode
    data is not UNICODE_VERSION).
    """
    if unicodedata.unidata_version != UNICODE_VERSION:
        print("casefold-sync: %s has Unicode %s; the table is pinned to Unicode %s. Run this script "
              "with a python3 whose unicodedata.unidata_version is %s."
              % (sys.executable, unicodedata.unidata_version, UNICODE_VERSION, UNICODE_VERSION),
              file=sys.stderr)
        return 2
    if len(argv) == 2 and argv[1] == "--check":
        want = generate()
        try:
            with open(OUT, encoding="utf-8") as f:
                have = f.read()
        except OSError as e:
            print("casefold-sync: cannot read %s: %s" % (OUT, e), file=sys.stderr)
            return 1
        if have != want:
            print("casefold-sync: Ideil/Core/CaseFold.lean is stale; regenerate with\n"
                  "  python3 -I scripts/gen-casefold.py > Ideil/Core/CaseFold.lean",
                  file=sys.stderr)
            return 1
        print("casefold-sync: Ideil/Core/CaseFold.lean up to date (Unicode %s)"
              % unicodedata.unidata_version)
        return 0
    if len(argv) == 1:
        sys.stdout.write(generate())
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
