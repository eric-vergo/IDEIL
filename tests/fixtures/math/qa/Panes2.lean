/-- The sum of the first $n$ odd numbers is $n^2$:
$$\sum_{i<n} (2i+1) = n^2.$$
Norm $‖x‖ ≤ 1$, a bad $\eps > 0$ and a long $a_1 + a_2 + a_3 + a_4 + a_5 + a_6 + a_7 + a_8 + a_9 + a_{10} + a_{11} + a_{12} + a_{13} + a_{14} + a_{15} + a_{16} + a_{17} + a_{18}$ end. -/
def oddSum (n : Nat) : Nat := n * n

#eval IO.println "oddSum 3 is $3^2 = 9$, norm $‖x‖ ≤ 1$, bad $\\eps$, and the display
$$\\int_0^1 x\\,dx = \\frac{1}{2}$$
closes the message"
