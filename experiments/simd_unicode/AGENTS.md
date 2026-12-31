# simd_unicode

Keep this an x86 experiment. C++ and external libraries belong in the
benchmark. The proof treats GNAT intrinsics in Vectors as imports. GNATprove
ignores the vector_type representation pragmas. Keep the explicit aligned
value conversions so callers can pass unaligned slices.

Run both test modes after changing masks. The bit for the sixteenth byte
is outside the end mask. Seven pairs and the start of a triple used to take
the eight-pair path. Keep the width enumeration and upper-bound slices.

Keep the ASCII prefix loops fixed-size. Check native code and measure
both directions after changing their form. The SIMD paths have safety and
length proofs, with Unicode semantics checked by differential tests.
