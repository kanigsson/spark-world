# spark_simd

Keep the public model pure and independent of clients. The only trusted
bodies are CPU detection and wrappers for individual GCC intrinsics.
Direct contracts on the imports lose PALIGNR's immediate operand.
Keep literal offsets in the wrappers and check them in both test modes.

Keep vector_type on private register types. GNAT miscompiled a dynamic
aggregate with that attribute on Bytes. GNATprove ignores the attribute.
Use aligned values for conversions from unaligned strings. Keep the
constant-offset proof loops. Expression functions can expose unchecked
conversions to downstream proofs even inside the same package body.

After changing code generation, run the Fast_Strings proofs and Unicode
benchmark. Check that the AVX2 scan still loads two YMM registers per
64 bytes and that the dispatcher and SSE code remain free of AVX.
