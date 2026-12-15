"""Compare the same interrupted recovery on the extracted original and mutant."""

import argparse
from crash import KV, Machine, mutate, show
from replay import replay


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--replay", action="store_true", help="also crash both Ada drivers")
    args = parser.parse_args()
    source = (KV / "journal/store.adb").read_text()
    faulty = mutate(source, "early_clear")
    trace = Machine("journal", faulty).solve(2)
    if not trace:
        raise RuntimeError("expected a lost journal entry")
    show(trace, "journal", "sync")
    original = Machine("journal", source)
    control = original.simulate((f["args"], f["cut"], 0) for f in trace)
    if args.replay:
        print("Original")
        replay(KV, "journal", source, "sync", control)
        print("Early clear")
        replay(KV, "journal", faulty, "sync", trace)


if __name__ == "__main__":
    main()
