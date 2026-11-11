/-!
# Math fixture

Module doc with inline math $\alpha + \beta$ and a display block below the line:
$$\sum_{i=0}^n i^2 = \frac{n(n+1)(2n+1)}{6}$$
A paren form \(x \in \mathbb{R}\) and a bracket form \[a \le b\].
A multi-line block:
$$
\int_0^1 x^2 \, dx = \frac{1}{3}
$$
Escaped \$5 is money, so is an unclosed $x.
-/

/-- The sum $\sum_{i=0}^n i^2$ of the first squares. -/
def sumSq (n : Nat) : Nat := (List.range (n + 1)).foldl (fun a i => a + i * i) 0

-- a line comment with $x^2 + y^2 = z^2$
def money : String := "$5 and $x$ in a string are not math"

/- a block comment with $\pi \colon \R^3 \to \R^2$ and Verso's $`\epsilon > 0` -/
theorem sumSq_zero : sumSq 0 = 0 := rfl
