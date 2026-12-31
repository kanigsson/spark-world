# simd_unicode

Keep this an x86 experiment. C++ and external libraries belong in the
benchmark. In Vectors, only the single-instruction bindings are SPARK_Mode
Off. Contracts on the imports themselves lose PALIGNR's immediate
operand. GNATprove ignores vector_type. Keep it private to the native
register types. With that attribute on Bytes, GNAT miscompiled the
dynamic aggregate in the shuffle test. Keep the aligned value conversions
for unaligned slices and the constant-offset proof loops in vectors.adb.

Run both test modes after changing masks. The bit for the sixteenth byte
is outside the end mask. Seven pairs and the start of a triple used to take
the eight-pair path. Keep the width enumeration and upper-bound slices.

Keep the ASCII prefix loops fixed-size. Check native code and measure
both directions after changing their form. Keep the scalar parser in
UTF8_Model independent of the lookup tables. The Is_UTF8 proof connects
both through Valid_At. The last padded register is required even for an
exact multiple of 16 bytes. Both directions prove UTF16_Model.Decoded.
Keep that shared relation independent of the SIMD layouts. The two
transfer packages prove how groups extend a decoded prefix. In To_UTF8
the second store can overwrite unused bytes of the first.

Keep the dispatcher and SSE objects free of AVX instructions. The
two Unicode_Backend instances use different compiler switches and
must stay out of line at the dispatch boundary. SIMD_CPU trusts GCC's
feature test. Vectors.AVX2 uses the same single-instruction trust
boundary as Vectors. Keep the two 16-byte histories distinct. Check
the generated Scan loop for two YMM loads and a register accumulator.
