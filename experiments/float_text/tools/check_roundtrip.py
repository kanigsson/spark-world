"""Discharge the rational rounding-window obligations for the Cox round trip.

The cache certificate establishes the scaling identity and admissible grid
ranges from the compiled Ada tables. These queries compose those identities
for arbitrary mantissas and decimal coefficients using unbounded arithmetic.
"""

import subprocess
import sys
from fractions import Fraction


DEFINITIONS = """
(set-logic ALL)
(declare-const u Int)
(declare-const n Int)
; n=floor(2*x). The encoded value is n+ceil(2*x).
(define-fun encoded ((x Real) (u Int) (n Int)) Bool
  (and (<= n (* 2 x)) (< (* 2 x) (+ n 1))
       (= u (+ (* 2 n) (ite (= n (* 2 x)) 0 1)))))
(define-fun lower ((u Int) (odd Int)) Int (div (+ u 3 odd) 4))
(define-fun upper ((u Int) (odd Int)) Int (div (- u odd) 4))
(define-fun past-midpoint ((u Int) (step Int) (i Int)) Bool
  (or (> (div u step) i)
      (and (= (div u step) i)
           (or (> (mod u step) (div step 2))
               (and (= (mod u step) (div step 2)) (= (mod i 2) 1))))))
; i is the encoding minus the parser grid's base. It can be negative.
(define-fun past ((u Int) (h Int) (i Int)) Bool
  (ite (< i 0) true
    (ite (< i (* 2 h)) (past-midpoint u 4 i)
      (and (>= u (* 8 h)) (past-midpoint (- u (* 8 h)) 8 (- i (* 2 h)))))))
(declare-const h Int)
(declare-const m Int)
(declare-const c Int)
(declare-const x Real)
(declare-const y Real)
(declare-const odd Int)
(declare-const normal-grid Bool)
(declare-const skew Bool)
"""
PROBLEMS = {}


def prove(name, hypotheses, conclusion):
    PROBLEMS[name] = f"(assert {hypotheses})\n(assert (not {conclusion}))"


# Characterize both projections, including the two choices at an exact tie.
prove("formatter-endpoints", "(and (> x 0) (encoded x u n) (or (= odd 0) (= odd 1)))",
      """(and (= (>= c (lower u odd)) (ite (= odd 1) (> c x) (>= c x)))
              (= (<= c (upper u odd)) (ite (= odd 1) (< c x) (<= c x))))""")

# At width greater than one, floor(x)+1 is strictly inside. At unit width
# the integral center itself is a witness.
prove("wide-window", "(and (> x 0) (<= c x) (< x (+ c 1)) (> (- y x) 1))",
      "(and (> (+ c 1) x) (< (+ c 1) y))")
prove("unit-window", "(and (= (- y x) 1) (= (+ x (/ 1.0 2)) (to_real m)))",
      "(and (> m x) (< m y))")

# x is measured in the parser field's ulps. m and y use source-field ulps.
# Only the lowest field permits subnormals. In all other fields the lower
# endpoint at the hidden bit is asymmetric. h is even at either precision.
DOMAIN = """
  (>= h 2) (= (mod h 2) 0) (<= 1 m) (< m (* 2 h))
  (encoded x u n) (<= 0 x) (< x (* 4 h)) (=> normal-grid (>= x h))
"""
SOURCE_CELL = """
  (ite (= (mod m 2) 0)
    (and (>= y (- m (ite skew (/ 1.0 4) (/ 1.0 2)))) (<= y (+ m (/ 1.0 2))))
    (and (> y (- m (ite skew (/ 1.0 4) (/ 1.0 2)))) (< y (+ m (/ 1.0 2)))))
"""

# d = max(1, source_field) - parser_field. The two outer regimes cannot
# intersect the certified parser domain, even at the extreme power-of-two tie.
prove("d-at-least-three", f"(and {DOMAIN} {SOURCE_CELL} (>= m h) (>= x (* 8 y)))", "false")
prove("d-at-most-minus-two", f"(and {DOMAIN} {SOURCE_CELL} normal-grid (<= (* 4 x) y))", "false")

# For d=-1 the source field may itself be normal. In that case skew
# remains possible at m=h. Either value of skew is safe at this separation.
field_cases = {
    -1: "(and normal-grid (=> skew (= m h)))",
    0: "(and (=> normal-grid (>= m h)) (= skew (and normal-grid (= m h))))",
    1: "(and (>= m h) (= skew (= m h)))",
    2: "(and (>= m h) (= skew (= m h)))",
}
for d, field_facts in field_cases.items():
    relative = f"(+ m (* {d} h))"
    ratio = Fraction(2) ** d
    prove(f"rounding-cell-d={d}",
          f"(and {DOMAIN} {SOURCE_CELL} {field_facts} "
          f"(= (* {ratio.denominator} x) (* {ratio.numerator} y)))",
          f"(and (past u h (- {relative} 1)) "
          f"(not (past u h {relative})) (>= x (/ 1.0 2)))")

# The smallest nonzero cell and the largest finite cell bound the adjusted
# decimal orders of every selected numeral and prevent the parser's cutoffs.
for frac, bias in ((23, 127), (52, 1023)):
    assert Fraction(2) ** (-bias-frac) >= Fraction(10) ** -324
    assert (2**(frac+1) - Fraction(1, 2)) * Fraction(2) ** (bias-frac) < 10**309


def main(solver):
    for name, problem in PROBLEMS.items():
        run = subprocess.run([solver, "-in", "-T:30"],
                             input=DEFINITIONS + problem + "\n(check-sat)\n",
                             capture_output=True, text=True)
        if run.returncode or run.stdout.strip() != "unsat":
            sys.exit(f"{name}: {run.stdout}{run.stderr}")
    print(f"{len(PROBLEMS)} symbolic rounding-window obligations discharged")


if __name__ == "__main__":
    if not __debug__:
        sys.exit("run with Python assertions enabled")
    main(sys.argv[1] if len(sys.argv) > 1 else "z3")
