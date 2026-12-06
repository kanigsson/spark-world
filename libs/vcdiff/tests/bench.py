"""Measure suffix construction, indexed encoding, patch bytes and whole-process peak RSS."""
import argparse
from pathlib import Path
import random
import resource
import statistics
import subprocess
import tempfile

DRIVER = Path(__file__).resolve().parents[1] / "obj/tests-normal/codec_driver"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sizes", type=int, nargs="+", default=[65536, 262144, 1048576])
    parser.add_argument("--repeats", type=int, default=3)
    parser.add_argument("--stack-mib", type=int, default=8)
    parser.add_argument("--legacy-index", action="store_true",
                        help="use the function that constructs its own workspace")
    args = parser.parse_args()
    encoder = "encode" if args.legacy_index else "encode-workspace"

    def stack():
        _, hard = resource.getrlimit(resource.RLIMIT_STACK)
        resource.setrlimit(resource.RLIMIT_STACK, (args.stack_mib * 1024**2, hard))

    print("bytes case index_ms encode_ms patch_bytes peak_KiB", flush=True)
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        old, new, patch, restored = [root / name for name in ("old", "new", "patch", "restored")]
        for n in args.sizes:
            rng = random.Random(3284 + n)
            src = rng.randbytes(n)
            quarter = n // 4
            cases = {"moved": (src, src[quarter:] + src[:quarter]),
                     "unrelated": (src, rng.randbytes(n)),
                     "periodic": ((b'ab' * n)[:n], (b'ba' * n)[:n])}
            for name, (a, b) in cases.items():
                old.write_bytes(a)
                new.write_bytes(b)
                samples = []
                for _ in range(args.repeats):
                    run = subprocess.run(
                        [DRIVER, encoder, old, new, patch, "rss"],
                        preexec_fn=stack, capture_output=True, text=True, check=True)
                    values = run.stdout.replace("index_s=", "").replace("encode_s=", "").split()
                    samples.append((float(values[0])*1000, float(values[1])*1000, int(values[3])))
                subprocess.run([DRIVER, "decode", old, patch, restored, str(n)],
                               preexec_fn=stack, check=True)
                assert restored.read_bytes() == b
                sort_ms, encode_ms, rss = map(statistics.median, zip(*samples))
                print(n, name, f"{sort_ms:.2f}", f"{encode_ms:.2f}", patch.stat().st_size, int(rss), flush=True)


if __name__ == "__main__":
    main()
