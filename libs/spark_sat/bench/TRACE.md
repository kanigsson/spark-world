# Extract Boolean snapshots from Libadalang

Use a Libadalang build with `nameres` on PATH and the Langkit solver traces
enabled. Start in `libs/spark_sat` and set `SPARK2014` to a prepared
SPARK 2014 checkout. Run in scratch so the debug configuration and large
outputs stay outside both projects.

```sh
bench=$PWD/bench
work=$(mktemp -d)
cd "$work"
printf 'LANGKIT.SOLVER.SOLVE=yes\nLANGKIT.SOLVER.TIMING=yes\n' > .gnatdebug
nameres --all -j 1 --stats --no-abort-on-failures \
    -P "$SPARK2014/gnat2why/gnat2why.gpr" \
    "$SPARK2014/src/why/gnat2why-expr.adb" > trace 2>&1
tail -12 trace
python3 "$bench/extract.py" trace --max-variables 128 \
    --compact events.jsonl --sample sample.json > cases.json
python3 "$bench/replay.py" cases.json
python3 "$bench/replay.py" sample.json --timeout 60
```

Build the [replay driver](README.md) first. Inspect the resolver's final
statistics for failures since `--no-abort-on-failures` allows them. A run
with Libadalang 28.0.dev20261130 and SPARK 2014 at `df69ef88` produced a
3.9 GB trace.
For a smaller example use `$bench/../spark_sat.gpr` and
`$bench/../src/sat-engine.adb` as the project and file, and omit
`--max-variables` to use the default limit of 256.

The extractor targets this trace format. Use one worker to keep nested
calls ordered. A solver timing record ends each call. Each proposal sees
the initial formula and all earlier theory explanations for that call.
The extractor checks every candidate, including those above the output
limit, and verifies that each new explanation excludes its preceding
candidate. The replay measures fresh Boolean solves. Theory execution,
internal Boolean learning across proposals and surrounding name resolution
are outside the measurement.

- Standard output contains one snapshot per proposal through the original
  variable limit. Each has a one-based `call`, zero-based `step`, variable
  count `n`, signed clauses in `formula` and true variable IDs in `candidate`.
  At-most-one ranges expand to pairwise exclusions by default.
- `--compact` saves every call as a stream of JSON Lines. The initial record
  carries `n` and `formula`. Subsequent records carry `step` and `candidate`,
  a `delta` of added clauses or an `end` marker. All include the call ID.
  A native row `[0, lo, hi]` allows at most one true variable in that
  inclusive range. Expanding every snapshot of a large trace can require
  hundreds of billions of clauses. Set the output limit to zero to save
  only the optional files.
- `--sample` saves the first, middle and last proposals of the widest call
  and the call with the largest cumulative pairwise clause count in each
  variable range 2–32, 33–128, 129–1,024 and above 1,024. Ties use the first
  completed call. This targets expensive cases and overrepresents them.
  Ranges of six or more inputs use sequential prefix flags. The original
  candidate covers only the first `original_n` variables when flags are
  present. `--sequential` also selects that encoding for standard output.
