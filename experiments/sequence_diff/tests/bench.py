"""Measure native runtime separately from process peak RSS on Linux."""

from pathlib import Path
import resource
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def stack_limit():
    _, hard = resource.getrlimit(resource.RLIMIT_STACK)
    resource.setrlimit(resource.RLIMIT_STACK, (hard, hard))


def main():
    for method in ["reference", "ukkonen", "needleman_wunsch", "smith_waterman"]:
        for size in (256, 1536):
            print(method, size, flush=True)
            subprocess.run(
                [ROOT / "bin/measure",
                 method, str(size), "12"],
                preexec_fn=stack_limit, check=True,
            )


if __name__ == "__main__":
    main()
