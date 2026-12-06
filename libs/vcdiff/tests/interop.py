"""Bidirectional interoperability with xdelta3 and the RFC default table."""
import os
from pathlib import Path
import random
import subprocess
import tempfile

DRIVER = Path(__file__).resolve().parents[1] / "obj/tests-normal/codec_driver"
XDELTA = os.environ.get("XDELTA3", "xdelta3")


def integer(n):
    digits = [n % 128]
    while n >= 128:
        n //= 128
        digits.append(128 + n % 128)
    return bytes(reversed(digits))


def entries():
    yield [('R', 0, 0)]
    for n in range(18):
        yield [('A', n, 0)]
    for mode in range(9):
        for n in [0, *range(4, 19)]:
            yield [('C', n, mode)]
    for mode in range(9):
        for n in range(1, 5):
            for m in (range(4, 7) if mode < 6 else [4]):
                yield [('A', n, 0), ('C', m, mode)]
    for mode in range(9):
        yield [('C', 4, mode), ('A', 1, 0)]


def all_codes(source):
    windows = bytearray(b'\xd6\xc3\xc4\x00\x00')
    expected = bytearray()
    for code, ops in enumerate(entries()):
        data, inst, addr, out = bytearray(), bytearray([code]), bytearray(), bytearray()
        for op, n, mode in ops:
            if n == 0:
                n = 19
                inst.extend(integer(n))
            if op == 'C':
                addr.extend(integer(len(source) + len(out) if mode == 1 else 0))
                out.extend(source[:n])
            elif op == 'R':
                data.append(code)
                out.extend([code] * n)
            else:
                data.extend([code] * n)
                out.extend([code] * n)
        body = (integer(len(out)) + b'\0' + b''.join(map(integer, map(len, (data, inst, addr))))
                + data + inst + addr)
        windows.extend(b'\1' + integer(len(source)) + b'\0' + integer(len(body)) + body)
        expected.extend(out)
    assert code == 255
    return windows, expected


def main():
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        old, new, patch, restored = [root / p for p in ('old', 'new', 'patch', 'restored')]

        def run(*args):
            subprocess.run(args, check=True, stdout=subprocess.DEVNULL)

        def both_decode(expected):
            run(DRIVER, 'decode', old, patch, restored, str(len(expected)))
            assert restored.read_bytes() == expected
            run(XDELTA, '-df', '-s', old, patch, restored)
            assert restored.read_bytes() == expected

        source = random.Random(3284).randbytes(65536)
        old.write_bytes(source)
        wire, expected = all_codes(source)
        patch.write_bytes(wire)
        both_decode(expected)

        # SELF seeds both caches with 300, HERE selects 302, NEAR0 adds 1,
        # and SAME1 retrieves 300 using its low byte.
        inst = bytes([20, 36, 52, 132])
        addr = integer(300) + integer(len(source) + 4 - 302) + bytes([1, 44])
        body = bytes([16, 0, 0, len(inst), len(addr)]) + inst + addr
        patch.write_bytes(b'\xd6\xc3\xc4\0\0\1' + integer(len(source)) +
                          b'\0' + integer(len(body)) + body)
        both_decode(b''.join(source[p:p+4] for p in (300, 302, 301, 300)))

        cases = [b'', b'x', b'abcd' * 350, source, source[1024:] + source[:1024],
                 source[:8000] + bytes(range(256)) + source[8500:], bytes(reversed(source))]
        for expected in cases:
            new.write_bytes(expected)
            run(DRIVER, 'encode', old, new, patch)
            both_decode(expected)
            run(XDELTA, '-ef', '-S', 'none', '-A', '-n', '-s', old, new, patch)
            both_decode(expected)
        print('All 256 default opcodes and seven two-way xdelta3 cases passed.')


if __name__ == '__main__':
    main()
