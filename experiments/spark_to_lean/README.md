# SPARK to Lean

Export one Boolean expression function or one ghost procedure contract
and its transitive dependencies. The [illustrated guide](guide.html) walks
through the example, the accepted fragment and the trust assumptions.

Use Python 3.10+ with Libadalang, GNATprove with a matching GNAT installation,
and Lean 4. The translator invokes GNATprove in SPARK legality mode. Run
these commands from this directory.

```sh
make prove
make test
make flow
```

`make prove` builds the generated module and checks [Proof.lean](example/Proof.lean).
`make flow` runs GNATprove flow analysis on the example. Set `PYTHON`, `LEAN`
and `GNATPROVE` in an untracked `local.mk` to select tools.

For a different entry point, pass the GPR project and a case-insensitive
subprogram name in a project source. The file path is relative to the current
directory. The following exports the function without its callers.

```sh
python3 -B translate.py -P example/demo.gpr example/switches.ads:Output
```

Success writes Lean definitions to standard output. A procedure produces a
`Prop` to prove separately. Failure returns nonzero and reports the problem
on standard error. No result is imported into GNATprove.
