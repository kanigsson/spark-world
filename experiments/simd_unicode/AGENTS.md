# simd_unicode

The codec lives in `libs/fast_strings`. Keep this experiment as the x86
comparison driver only. The benchmark calls the public library and
directly times its portable and SSE validators as separate baselines.
Keep C++ and external Unicode libraries out of the shipped library.
