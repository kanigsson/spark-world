"""Run with python3 bench/test_extract.py."""
from collections import Counter
from itertools import product
import unittest

from extract import Call, END, SOLVE, extract


def parse(events):
    trace = (event if event == END else SOLVE + event for event in events)
    return list(extract(trace, None, Counter()))


class TraceTest(unittest.TestCase):
    def test_projection(self):
        for width in range(1, 9):
            call = Call(1, width, [[0, 1, width]])
            call.models = [[]]
            call.ends = [1]
            for sequential in (False, True):
                case = call.snapshot(0, sequential)
                projections = []
                for model in product((False, True), repeat=case["n"]):
                    if all(any((x > 0) == model[abs(x) - 1] for x in row)
                           for row in case["formula"]):
                        projections.append(model[:width])
                self.assertCountEqual(
                    projections, [m for m in product((False, True), repeat=width)
                                  if sum(m) <= 1])

    def test_nested(self):
        start = [" 3 vs  3", "clauses: 2", "(1) & (0 | 2 | 3)", "Trying with:  1"]
        learn = "Learning the following clauses:"
        accept = [learn, "(2 | 3)", "Trying with:  1 & 2", END]
        nested = start + start + [learn, "(¬1)", END] + accept
        self.assertEqual([(c.number, step) for c, step in parse(nested)],
                         [(1, 0), (2, 0), (2, None), (1, 1), (1, None)])
        for invalid in [start, start + [learn, "(1)", END],
                        start + [learn, "(3)", *accept[2:]],
                        start[:-1] + ["Trying with:  1 & 2 & 3", END]]:
            self.assertRaises(ValueError, parse, invalid)


if __name__ == "__main__":
    unittest.main()
