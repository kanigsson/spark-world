// The original P4 configuration defines its own byte order macros.
// Include the standard headers first, as in simdutf's benchmark.
#include <cstdio>
#include <cstdlib>
#include <stdlib.h>
#undef LITTLE_ENDIAN
#undef BIG_ENDIAN
#undef BYTE_ORDER
#include "libu8u16_LE.c"
