# Geometry

Keep the library and its ghost model in SPARK. `make prove` checks every
library unit with unproved checks treated as errors. The test driver uses
ordinary Ada I/O. Keep external oracles independent of the production formulas.

Run the assertion-enabled witnesses with the same FSF GNAT as the proof.
The FSF 16.1 runtime's magnitude-two fast path for Big_Integer exponentiation
keeps the negative sign for even powers. The unbounded distance model uses
multiplication, which evaluates correctly in the checked binary.
