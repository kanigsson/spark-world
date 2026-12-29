# SPARK to Lean

Export one expression function or ghost procedure contract and its transitive
dependencies. The supported types are `Standard.Boolean`, enumerations with
identifier literals and plain records. The translator follows field types,
resolves record aggregates and requires structural equality.
The [illustrated guide](guide.html) walks
through both examples, the accepted fragment and the trust assumptions.

Use Python 3.10+ with Libadalang, GNATprove with a matching GNAT installation,
and Lean 4. The translator invokes GNATprove in SPARK legality mode. Run
these commands from this directory.

```sh
make prove
make test
make flow
```

`make prove` builds both generated modules and checks the [Boolean switch
proof](example/Proof.lean) and the [signal proof](example/SignalsProof.lean).
`make flow` runs GNATprove flow analysis on both examples. Set `PYTHON`, `LEAN`
and `GNATPROVE` in an untracked `local.mk` to select tools.

For a different entry point, pass the GPR project and a case-insensitive
subprogram name in a project source. The file path is relative to the current
directory. The first command exports a function without its callers. The
second exports the signal lemma.

```sh
python3 -B translate.py -P example/demo.gpr example/switches.ads:Output
python3 -B translate.py -P example/demo.gpr example/signals.ads:Lemma_Disabled
```

Success writes Lean definitions to standard output. A procedure produces a
`Prop` to prove separately. Failure returns nonzero and reports the problem
on standard error. No result is imported into GNATprove.
