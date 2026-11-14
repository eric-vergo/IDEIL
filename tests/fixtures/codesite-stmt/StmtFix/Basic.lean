/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import StmtFix.BlueprintAttr

/-!
# Declarations with informal statements from each source
-/

namespace StmtFix

/-- Stated in the TeX blueprint, which wins over this docstring's $x$ and the attribute. -/
@[blueprint "tex-thm" (statement := /-- The attribute's text, not shown. -/)]
theorem tex_thm : 1 + 1 = 2 := rfl

/-- A docstring with math $y$, which the attribute wins over. -/
@[blueprint "attr-def"
  (title := "Doubling")
  (statement := /-- For $x \in \R$ we set
  $$ d(x) = 2x. $$
  -/)
  (proof := /-- Immediate. -/)]
def attr_def (x : Nat) : Nat := 2 * x

/-- The sum $a + b$ is commutative. -/
theorem doc_thm (a b : Nat) : a + b = b + a := Nat.add_comm a b

/-- A plain docstring, without math. -/
theorem plain_thm : True := trivial

@[blueprint (statement := /-- <script>alert(1)</script> \href{javascript:alert(2)}{click} and
  $\$<b>$ -/)]
theorem hostile : True := trivial

end StmtFix
