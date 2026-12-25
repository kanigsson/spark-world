# GNAT.Regpat lazy repetition

[The patch](gnat-regpat-lazy.patch) is relative to the GCC repository root.
It changes only the known-literal arm of Match_Simple_Operator and adds one
gnat.dg run test. The GCC [source at d245516](https://github.com/gcc-mirror/gcc/blob/d245516e4d06fa20ca7205beb18785c5d382c471/gcc/ada/libgnat/s-regpat.adb)
and the GNAT Pro 28.0w body used for the comparison are identical.

Run `git apply --check /path/to/gnat-regpat-lazy.patch` at the GCC root,
then `git apply /path/to/gnat-regpat-lazy.patch`. No changes to installed
tools are needed for the following self-contained test.

```sh
taskset -c 6 python3 run.py --samples 15 --raw /tmp/times.txt
```

Choose an allowed CPU. The script uses the current GNAT installation by
default or accepts `--source /path/to/gcc/ada/libgnat`. It applies the diff
to a temporary copy, compiles the control and corrected runtime unit with
the same compiler and options, checks both link maps for each program,
and runs the new gnat.dg test as a standalone main. No DejaGNU run is
implied. Use Python 3.10 or later.

The lower bound is already consumed before scanning for the next literal.
The limit must be relative to Save. Comparing the remaining distance before
adding also avoids overflow near Integer'Last in this computation. After a
failed suffix, Old is the candidate before the recursive call. Resume at
Old + 1, checking the skipped bytes against the operand in the existing
Repeat call. When groups are present, Recurse_Match (Next, 0) restores
all of them, including group one. The no-capture path needs just the
saved position. Next has already been computed by the instruction loop.

The script expects the original regression to fail on the unpatched
control and pass on the corrected unit. Its separate grid exercises
96 patterns on every binary subject of length zero through six. It
checks direct and precompiled Boolean matching and the full match span
against a length and suffix oracle. Both GNAT Pro 28 and GNAT FSF 16.1
gave 207 false positives and 238 false negatives before the change,
and zero after it.

The benchmark compiles once. It alternates process order and reports
the median of paired changes. The slowest relative case deliberately
forces repeated failed end assertions. On 129 copies of `a`, the old
matcher skips 64 valid candidates for the last `a`. The corrected
matcher tries all 129. On one Ryzen 9 3950X, 15 pairs with GNAT Pro
gave +81% on this case, +20% with a capture and +2% for an immediate
literal. The greedy and class controls moved by +0.1% and −3.1%.
Treat small changes as noise. Use `--samples 0` for correctness alone.
