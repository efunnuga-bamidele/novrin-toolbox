# Makes check values for CalcCoreTests by a second method: Python's fractions, and circuits solved
# with complex numbers and bisection instead of the formulas in docs/calc.md. Run: python3 reference.py
from fractions import Fraction as F
import random, cmath, math
random.seed(7)

def expr(d):
    if d == 0:
        n = random.choice(["%d" % random.randint(0, 99999), "%d.%0*d" % (random.randint(0, 999), random.randint(1, 6), random.randint(0, 9))])
        return n, F(n)
    a, x = expr(d - 1); b, y = expr(random.randint(0, d - 1)); o = random.choice("+-*/")
    if o == "/" and y == 0: o = "+"
    v = x + y if o == "+" else x - y if o == "-" else x * y if o == "*" else x / y
    return "(%s) %s (%s)" % (a, o, b), v

def conductor(circ, metal, lay, A, T):
    rho, al, pure = (.0206, .00393, .017241) if metal == "copper" else (.0325, .00403, .028264)
    w = 1 + al * (T - 20); k = 1
    if circ != "dc":
        xs = math.sqrt(8 * math.pi * 60 * 1e-7 / (pure * w / A)); y = xs**4 / (192 + .8 * xs**4)
        k = 1 + y + y * .85**2 * (.312 * .85**2 + 1.18 / (y + .27))
    return rho * w / A * k, 0 if circ == "dc" else (.12e-3 if lay == "together" else .25e-3)

def solve(circ, U, load, pf, L, metal, lay, A, T):
    r, x = conductor(circ, metal, lay, A, T)
    three = circ == "three"                                 # one phase of a star; the loop for the others
    Z = complex(r, x) * L * (1 if three else 2); Us = U / math.sqrt(3) if three else U
    phi = math.acos(pf)
    def source(V):
        i = load[1] if load[0] == "current" else load[1] / ((3 if three else 1) * V * pf)
        return abs(V + cmath.rect(i, -phi) * Z), i
    lo, hi = Us * 0.55, Us
    for _ in range(200):
        m = (lo + hi) / 2
        if source(m)[0] > Us: hi = m
        else: lo = m
    V = (lo + hi) / 2
    return (Us - V) * (math.sqrt(3) if three else 1), (Us - V) / Us * 100, source(V)[1]

for _ in range(40):
    e, v = expr(4); print('    ("%s", "%s/%s"),' % (e, v.numerator, v.denominator))
print()
for c in [("dc", 12, ("power", 120), 1, 5, "copper", "together", 6, 20), ("dc", 48, ("current", 50), 1, 8, "copper", "together", 16, 70),
          ("single", 230, ("current", 16), 1, 25, "copper", "together", 2.5, 70), ("single", 230, ("power", 3500), .9, 60, "copper", "together", 4, 70),
          ("single", 120, ("current", 15), .85, 30, "copper", "apart", 3.31, 75), ("three", 400, ("power", 22000), .95, 80, "copper", "together", 6, 90),
          ("three", 400, ("current", 300), .8, 150, "aluminium", "apart", 240, 70), ("three", 480, ("power", 250000), .8, 200, "copper", "apart", 240, 90),
          ("three", 400, ("current", 700), .85, 100, "copper", "apart", 630, 70), ("three", 690, ("power", 90000), .8, 300, "aluminium", "together", 70, 90)]:
    circ, U, l, pf, L, m, lay, A, T = c
    print('    (.%s, %s, .%s(%s), %s, %s, .%s, .%s, %s, %s, %.9f, %.9f, %.9f),' % ((circ, U) + l + (pf, L, m, lay, A, T) + solve(*c)))
