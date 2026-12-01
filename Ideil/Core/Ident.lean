/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Identifier characters

This module holds `isIdentChar` and the identifier word under the cursor. The tree has **six
identifier predicates, which are different on purpose**. A merge of them changes behavior.
Whole-word find stays on `isIdentChar`.

* `Ideil.Core.isIdentChar` (here). Whole-word find and search use it (`Regex.wordEdgeL/R`, `Search`,
  `Sorries`), and so does the highlight of the Search panel. It accepts ASCII letters and digits,
  `_ ' ! ?`, Greek (but not `λ Π Σ`), polytonic Greek, subscripts and superscripts, letter-like
  symbols, and script and double-struck letters. It accepts **no Latin-1 letters**.
* `Ideil.Lang.Lex.isIdRest`. The highlighting, the outline and the embedded engine use it. It is the
  rule of Lean (`isLetterLike`, numeric and letter subscripts), **with Latin-1 and Latin Extended-A
  letters**.
* `Ideil.Core.Buffer.isWordChar`. Word motions, `Buffer.wordAt`, completion prefixes and
  `identWordAt?` use it. It accepts each non-ASCII character outside a short list of symbols (thus
  `é` and `≔`).
* `Ideil.Lang.ScanUtil.isIdRest`. The non-Lean scanners (TOML, YAML, JSON, shell, Python, Markdown)
  use it. It accepts ASCII letters, digits and `_`.
* `Regex` `\w`. Regular expressions use it (JavaScript semantics). It is `[A-Za-z0-9_]`.
* `OutlineLean.isAsciiIdRest`. The fast path of the byte scanner of the outline uses it. It is the
  ASCII part of the Lean rule, on bytes.
-/

namespace Ideil.Core

/-- A character that can be part of a Lean identifier (ASCII letters, digits, `_ ' ! ?`, Greek
letters other than `λ Π Σ`, sub/superscripts, letter-like symbols). -/
def isIdentChar (c : Char) : Bool :=
  c.isAlphanum || c == '_' || c == '\'' || c == '!' || c == '?' ||
  (c.val ≥ 0x370 && c.val ≤ 0x3FF && c != 'λ' && c != 'Π' && c != 'Σ') ||
  (c.val ≥ 0x1F00 && c.val ≤ 0x1FFE) || (c.val ≥ 0x2070 && c.val ≤ 0x209C) ||
  (c.val ≥ 0x2100 && c.val ≤ 0x214F) || (c.val ≥ 0x1D49C && c.val ≤ 0x1D59F)

/-- The identifier word around `p` (the run of `Buffer.wordAt`, as codepoint columns
`(start, stop)`). The result is `none` when that run is empty or starts with a digit. It is also
`none` when the run holds a character that is not a word character (`isWordChar`). The docs lookup
(`RunDocs.wordAt`) and Go to Definition (`State.identAt`) both use it. The function reads only the
run (`Buffer.wordAt`). -/
def Buffer.identWordAt? (b : Buffer) (p : Pos) : Option (Nat × Nat) :=
  let (a, e) := b.wordAt p
  let cs := (Text.window (b.getLine p.line) a (e - a) b.hint).toList
  if a < e && cs.all Buffer.isWordChar && !(cs.headD '0').isDigit then some (a, e) else none

end Ideil.Core
