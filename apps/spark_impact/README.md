# spark-impact

Select the spark-world components affected by a change, in dependency order.
Use Git for actual changes or name components to explore a hypothetical change.

Build from the repository root with Python 3.11 or later, Git and GPRbuild.

```sh
make -C apps/spark_impact build
export PATH="$PWD/apps/spark_impact/bin:$PATH"
spark-impact
spark-impact --base origin/main --at HEAD --explain
spark-impact --explain experiments/sequence_diff
spark-impact --run test libs/directed_graphs
```

The third example prints one explanation per selected component.

```text
experiments/sequence_diff
  changed
apps/spark_diff
  depends on experiments/sequence_diff
apps/spark_review
  depends on apps/spark_diff -> experiments/sequence_diff
apps/repo
  depends on apps/spark_diff -> experiments/sequence_diff
```

## Selecting work

- With no arguments, compare HEAD with the working tree, including staged
  edits and non-ignored untracked files. Renames count on both sides.
  `--base` changes the baseline commit and `--at` reads a target commit
  directly from Git. The comparison is between those endpoints.
- Component arguments replace Git change detection. `--all` selects every
  component. Both modes use the target's dependency declarations.
- Default output is one project directory per line. `--json` returns an array
  of paths, each starting at the selected component and ending at a changed
  one. A singleton is a direct change. Explanations need not be shortest.
- `--run build|test|flow|prove` invokes Make once per selected component in
  the working tree and stops at the first failure. Component Makefiles can
  themselves invoke other targets. A dependency cycle anywhere in the graph
  produces an error with a closed path before any target runs.

Use a baseline known to have passed the requested target under the same
conditions. The tool stores no build results and never advances the baseline.
After a failure, rerun against the same good baseline. Use `--all` if results
are missing or the toolchain or other external inputs changed. Make and the
underlying tools manage their own artifacts.

## Component model

Each directory immediately under `apps/`, `libs/` or `experiments/` with a
root Makefile or GPR file is one component. Every changed file inside it
counts, including documentation. Deleted components have no target to run.
Adding or removing a dependency changes its consumer's declaration, which
seeds that consumer even if the edge no longer exists. A dangling cross-project
GPR import is an error.

The adapter reads literal GPR imports and extensions across the component,
including demos, benchmarks and tests, Alire path pins and recursive
`$(MAKE) -C ... build|prove|flow` prerequisites. A delegated client test such
as the one in [sequence_diff](../../experiments/sequence_diff/Makefile) does
not reverse the dependency. All targets share this conservative graph.

Changes to [testing](../../tools/testing/), [clitest.py](../../tools/clitest.py)
and [terminal_screen.py](../../tools/terminal_screen.py) select their importers
and downstream users. Other changes under `tools/` select everything. Files
outside the tiers and `tools/` have no effect. The adapter follows the
literal conventions in this repository. It does not evaluate arbitrary
Make expressions, discover runtime file accesses or track external packages.

## What is proved

[Impact_Plans](src/impact_plans.ads) takes a directed graph and a set of
seeds. Edges point from users to dependencies. It uses the proved topological
sort in [directed_graphs](../../libs/directed_graphs/README.md). On an acyclic
graph it processes each vertex once, scanning the edges for a dependency
already selected. This takes O(V × E + V) time and O(V + E) space. The worker
accepts up to 4,096 vertices and 65,536 edges.

`Explain` constructs an actual walk to a seed for every selection.
`Reaches_Seed` proves the converse for any walk. Together these give exact
selection for the supplied graph. In the cyclic case the contract supplies
a nonempty closed walk.

`Equivalent_To_Clean` compares abstract result values. For an unseeded
component, its previous result must match the clean one when its dependencies
match clean results. For a rebuilt component, evaluation on matching inputs
must give the clean result. Reused components keep their previous results.
Under these local assumptions the proof establishes equality of the entire
incremental and clean result arrays. This requires a complete dependency
model and deterministic evaluation. Git, discovery, the text protocol,
execution of Make and the behavior of individual projects are outside SPARK.

Run `make test`, `make test-contracts`, `make flow`, `make prove` and
`make format-check` here. The tests compare against transitive closure on
all digraphs through three vertices and all five-vertex DAGs in a fixed
order, with every seed subset. Disposable Git repositories exercise the CLI.
The graph library has its own proof target.
