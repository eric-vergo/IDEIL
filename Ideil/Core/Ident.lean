/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Identifier characters

The home of `isIdentChar` and of the identifier word under the cursor. The tree has **six
identifier predicates, on purpose different** (merging them would change behaviour; whole-word
find stays on `isIdentChar`):

* `Ideil.Core.isIdentChar` (here), used by whole-word find and search (`Regex.wordEdgeL/R`,
  `Search`, `Sorries`) and the Search panel's highlight: ASCII letters and digits, `_ ' ! ?`,
  Greek but `λ Π Σ`, polytonic Greek, sub/superscripts, letter-like symbols, script and
  double-struck letters; **no Latin-1 letters**.
* `Ideil.Lang.Lex.isIdRest`, used by highlighting, the outline and the embedded engine: Lean's own
  rule (`isLetterLike`, numeric and letter subscripts), **with Latin-1 and Latin Extended-A
  letters**.
* `Ideil.Core.Buffer.isWordChar`, used by word motions, `Buffer.wordAt`, completion prefixes and
  `identWordAt?`: any non-ASCII character outside a short symbol list (so `é`, `≔`).
* `Ideil.Lang.ScanUtil.isIdRest`, used by the non-Lean scanners (TOML, YAML, JSON, shell, Python,
  Markdown): ASCII letters, digits, `_`.
* `Regex` `\w`, used by regular expressions (JavaScript semantics): `[A-Za-z0-9_]`.
* `OutlineLean.isAsciiIdRest`, used by the outline's byte scanner fast path: the ASCII part of the
  Lean rule, on bytes.
-/

namespace Ideil.Core

/-- A character that can be part of a Lean identifier (ASCII letters, digits, `_ ' ! ?`, Greek
letters other than `λ Π Σ`, sub/superscripts, letter-like symbols). -/
def isIdentChar (c : Char) : Bool :=
  c.isAlphanum || c == '_' || c == '\'' || c == '!' || c == '?' ||
  (c.val ≥ 0x370 && c.val ≤ 0x3FF && c != 'λ' && c != 'Π' && c != 'Σ') ||
  (c.val ≥ 0x1F00 && c.val ≤ 0x1FFE) || (c.val ≥ 0x2070 && c.val ≤ 0x209C) ||
  (c.val ≥ 0x2100 && c.val ≤ 0x214F) || (c.val ≥ 0x1D49C && c.val ≤ 0x1D59F)

/-- The identifier word around `p` (`Buffer.wordAt`'s run, codepoint columns `(start, stop)`):
`none` when that run is empty, holds a non-word character (`isWordChar`) or starts with a digit.
Docs lookup (`RunDocs.wordAt`) and Go to Definition (`State.identAt`) both use it. Only the run is
read (`Buffer.wordAt`). -/
def Buffer.identWordAt? (b : Buffer) (p : Pos) : Option (Nat × Nat) :=
  let (a, e) := b.wordAt p
  let cs := (((b.getLine p.line).drop a).take (e - a)).toString.toList
  if a < e && cs.all Buffer.isWordChar && !(cs.headD '0').isDigit then some (a, e) else none

end Ideil.Core
