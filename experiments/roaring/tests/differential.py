"""Compare both wire directions and all four operations with CRoaring."""

import argparse
import ctypes as c
from pathlib import Path
import random
import struct
import subprocess
import tempfile


def run(library):
    lib = c.CDLL(library)

    def bind(name, result, *args):
        fn = getattr(lib, "roaring_bitmap_" + name)
        fn.restype, fn.argtypes = result, args
        return fn

    ptr, size, u32 = c.c_void_p, c.c_size_t, c.c_uint32
    of = bind("of_ptr", ptr, size, c.POINTER(u32))
    free = bind("free", None, ptr)
    optimize = bind("run_optimize", c.c_bool, ptr)
    nbytes = bind("portable_size_in_bytes", size, ptr)
    write = bind("portable_serialize", size, ptr, ptr)
    read = bind("portable_deserialize_safe", ptr, ptr, size)
    equal = bind("equals", c.c_bool, ptr, ptr)
    ops = {op: bind(fn, ptr, ptr, ptr) for op, fn in
           [("union", "or"), ("intersection", "and"), ("difference", "andnot"),
            ("symmetric_difference", "xor")]}
    rng = random.Random(292)
    cases = [[], [0, 65535, 65536, 2**32-1], range(4096), range(4097),
             range(65536), range(0, 65536, 2), range(2**32-65536, 2**32),
             [i << 16 for i in range(65536)]]
    cases += [sorted({rng.randrange(32) * 65536 + rng.randrange(65536)
                      for _ in range(1000)}) for _ in range(8)]
    cases += [[v for k in range(n) for v in range(k*65536, k*65536+2000)]
              for n in (1, 2, 3, 4, 5)]
    maps = [of(len(a), (u32 * len(a))(*a)) for a in cases]

    def wire(m):
        buf = c.create_string_buffer(nbytes(m))
        assert write(m, buf) == len(buf)
        return buf.raw

    def check(expected, *args):
        subprocess.run(["bin/driver", a, out, *args], check=True)
        data = out.read_bytes()
        got = read(data, len(data))
        assert got and equal(got, expected)
        free(got)

    with tempfile.TemporaryDirectory() as tmp:
        a, b, out = [Path(tmp) / path for path in ("a", "b", "out")]
        values = Path(tmp) / "values"
        for i, m in enumerate(maps):
            values.write_bytes(b"".join(struct.pack("<I", v) for v in cases[i]))
            subprocess.run(["bin/driver", "--values", values, out], check=True)
            encoded = out.read_bytes()
            built = read(encoded, len(encoded))
            assert built and equal(m, built)
            free(built)
            for runs in (False, True):
                if runs:
                    optimize(m)
                a.write_bytes(wire(m))
                check(m)
                subprocess.run(["bin/driver", "--members", a, values], check=True)
            other = maps[(i+3) % len(maps)]
            b.write_bytes(wire(other))
            for op, fn in ops.items():
                expected = fn(m, other)
                check(expected, b, op)
                free(expected)

        # The specification accepts runs above the recommended writer limit.
        data = (struct.pack("<IBHHH", 12347, 1, 0, 32767, 32768) +
                b"".join(struct.pack("<HH", i, 0) for i in range(0, 65536, 2)))
        a.write_bytes(data)
        check(maps[5])

        # A run cookie can also describe a bitmap with no run containers.
        a.write_bytes(struct.pack("<IBHH", 12347, 0, 0, 4095)
                      + struct.pack("<4096H", *range(4096)))
        check(maps[2])

        # The format specification's worked example, independent of either writer.
        a.write_bytes(bytes.fromhex("3b30010002 00000200 02006300 "
                                    "05000a00e803 010000006300"))
        expected_values = [5, 10, 1000, *range(131072, 131172)]
        example = of(len(expected_values), (u32 * len(expected_values))(*expected_values))
        check(example)
        free(example)

        sample = wire(maps[1])
        bad = [sample[:i] for i in range(len(sample))] + [sample+b"x"]
        bad += [bytes.fromhex(h) for h in (
            "3a30010000000000",  # upper cookie
            "3a30000001000100",  # excessive directory
            "3a30000001000000000000000f0000000000",  # offset
            "3a30000001000000000001001000000001000100",  # duplicate low
            "3b30000001000000000100ffff0100",  # overflowing run
            "3b300000010000020002000100010002000000",  # overlapping runs
            "3b3000000100000100010001000000",  # run cardinality
            "3a300000020000000000000000000000180000001a00000000000100", # duplicate key
        )]
        bad += [struct.pack("<IIHHI", 12346, 1, 0, 4096, 16) + bytes(8192)]
        for data in bad:
            a.write_bytes(data)
            assert subprocess.run(["bin/driver", a, out]).returncode == 1
    for m in maps:
        free(m)
    print(f"{len(maps)*9+3} CRoaring comparisons and {len(bad)} malformed inputs passed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("library", help="CRoaring shared library")
    run(parser.parse_args().library)
