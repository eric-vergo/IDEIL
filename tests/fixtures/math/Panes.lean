/-- The sum of the first $n$ odd numbers is $n^2$:
$$\sum_{i<n} (2i+1) = n^2.$$
The ratio $\frac{\sqrt{a}}{b}$ is a line of its own height. -/
def oddSum (n : Nat) : Nat := n * n

#eval IO.println "oddSum 3 is $3^2 = 9$, and the display
$$\\int_0^1 x\\,dx = \\frac{1}{2}$$
closes the message"
