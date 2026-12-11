"""Independent closure oracle and end-to-end tests on two Git snapshots."""
import itertools
import json
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools"))
import clitest

CLI = Path(clitest.binary("IMPACT_BIN", ROOT / "apps/spark_impact/bin/spark-impact"))
checks = clitest.Checks()


def invoke(cwd, *args, fails=False):
    result = subprocess.run([CLI, *args], cwd=cwd, text=True, capture_output=True)
    checks.ok((result.returncode != 0) == fails, (args, result))
    return result.stderr if fails else result.stdout


def subsets(items):
    for count in range(len(items) + 1):
        yield from itertools.combinations(items, count)


def oracle():
    # All digraphs through three vertices, then every DAG in one fixed
    # topological order on five vertices. Exercise every possible seed set.
    count = 0
    for n in (0, 1, 2, 3, 5):
        vertices = range(1, n + 1)
        arcs = [(u, v) for u in vertices for v in vertices if n < 5 or u > v]
        cases = []
        requests = []
        for edges in subsets(arcs):
            reachable = set(edges)
            for k in vertices:
                reachable.update((u, v) for u in vertices for v in vertices
                                 if (u, k) in reachable and (k, v) in reachable)
            cyclic = any((v, v) in reachable for v in vertices)
            for seeds in subsets(vertices):
                selected = set(seeds) | {u for u, v in reachable if v in seeds}
                cases.append((edges, seeds, cyclic, selected))
                data = [n, len(edges), *(int(v in seeds) for v in vertices),
                        *itertools.chain.from_iterable(edges)]
                requests.append(" ".join(map(str, data)))
        output = subprocess.run([CLI.with_name("impact_worker")],
                                input="\n".join(requests) + "\n", text=True,
                                stdout=subprocess.PIPE, check=True).stdout
        for line, case in zip(output.splitlines(), cases, strict=True):
            edges, seeds, cyclic, selected = case
            kind, *tokens = line.split()
            checks.ok(kind == ("cycle" if cyclic else "plan"), (case, line))
            if cyclic:
                walk = list(map(int, tokens))
                checks.ok(len(walk) > 1 and walk[0] == walk[-1]
                          and all(e in edges for e in itertools.pairwise(walk)), (case, line))
            else:
                order = []
                walk = []
                for v in map(int, tokens):
                    if v:
                        walk.append(v)
                    else:
                        checks.ok(walk[-1] in seeds and not set(walk[:-1]).intersection(seeds)
                                  and all(e in edges for e in itertools.pairwise(walk)), (case, line))
                        order.append(walk[0])
                        walk = []
                checks.ok(not walk and len(order) == len(selected)
                          and set(order) == selected, (case, line))
                checks.ok(all(order.index(v) < order.index(u)
                              for u, v in edges if v in selected), (case, line))
            count += 1
    print(f"Checked {count} graph and seed combinations")


def snapshots(root):
    def git(*args):
        subprocess.run(["git", *args], cwd=root, check=True)

    def write(path, text):
        dest = root / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(text)

    def plan(*args):
        return json.loads(invoke(root / "apps/app", "--json", *args))

    git("init", "-q")
    git("config", "user.name", "Impact Test")
    git("config", "user.email", "test@example.invalid")
    recipe = "build:\n\t@echo $(notdir $(CURDIR)) >> ../../ran\n"
    for project in ("libs/a", "libs/b", "apps/app", "experiments/x"):
        write(project + "/Makefile", recipe)
    write("libs/a/a.gpr", "project A is end A;")
    write("libs/a/data", "old")
    write("libs/b/tests/b.gpr", '-- with "../../../experiments/x/x.gpr";\n'
          'LiMiTeD WiTh\n "../../../libs/a/a.gpr";\nproject B is end B;')
    write("apps/app/alire.toml", '[[pins]]\nb = { path = "../../libs/b" }\n')
    write("experiments/x/Makefile", recipe + "test:\n\t$(MAKE) -C ../../apps/app build\n")
    write("experiments/x/test.py", "import clitest\n")
    write("tools/clitest.py", "")
    write("tools/testing/testing.gpr", "project Testing is end Testing;")
    write("libs/b/b.gpr", 'with "../../tools/testing/testing.gpr";')
    git("add", ".")
    git("commit", "-qm", "base")
    chain = [["libs/a"], ["libs/b", "libs/a"], ["apps/app", "libs/b", "libs/a"],
             ["experiments/x", "apps/app", "libs/b", "libs/a"]]
    checks.ok(plan() == [])
    checks.ok(plan("libs/a") == chain)
    checks.ok(plan("apps/app", "libs/a") == chain[:2] + [["apps/app"], ["experiments/x", "apps/app"]])
    checks.ok("unknown component" in invoke(root, "libs/missing", fails=True))
    checks.ok("depends on libs/b -> libs/a" in invoke(root, "--explain", "libs/a"))
    checks.ok(invoke(root, "--all").splitlines() == [row[0] for row in chain])
    write("tools/clitest.py", "# changed")
    checks.ok(plan() == [["experiments/x"]])
    write("tools/clitest.py", "")
    write("tools/testing/testing.gpr", "-- changed")
    checks.ok(plan() == [row[:-1] for row in chain[1:]])
    write("tools/testing/testing.gpr", "project Testing is end Testing;")
    write("tools/project.mk", "# new shared rules")
    checks.ok(plan() == [[row[0]] for row in chain])
    (root / "tools/project.mk").unlink()
    write("libs/a/untracked\nfile", "new")
    checks.ok(plan() == chain)
    (root / "libs/a/untracked\nfile").unlink()
    write("libs/a/data", "changed")
    checks.ok(plan() == chain)
    git("add", "libs/a")
    checks.ok(plan() == chain)
    git("commit", "-qm", "input")
    write("libs/b/tests/b.gpr", "project B is end B;")
    checks.ok(plan() == [row[:-1] for row in chain[1:]])
    checks.ok(plan("libs/a") == [["libs/a"]])
    checks.ok(plan("--base", "HEAD~1", "--at", "HEAD") == chain)
    git("restore", "libs/b/tests/b.gpr")
    (root / "libs/a/Makefile").unlink()
    checks.ok(plan() == chain)
    checks.ok("without a Makefile" in invoke(root, "--run", "build", fails=True))
    write("libs/a/Makefile", recipe)
    write("apps/app/app.gpr", 'with "../../libs/a/a.gpr";')
    checks.ok(plan() == [["apps/app"], ["experiments/x", "apps/app"]])
    checks.ok(plan("libs/a")[2] == ["apps/app", "libs/a"])
    (root / "apps/app/app.gpr").unlink()
    git("mv", "libs/a/data", "apps/app/moved")
    checks.ok(plan() == chain[:2] + [["apps/app"], ["experiments/x", "apps/app"]])
    write("libs/b/Makefile", recipe + "\t@false\n")
    invoke(root, "--run", "build", "libs/a", fails=True)
    checks.ok((root / "ran").read_text().splitlines() == ["a", "b"])
    write("libs/b/Makefile", recipe)
    invoke(root, "--run", "build", "libs/a")
    checks.ok((root / "ran").read_text().splitlines() == ["a", "b", "a", "b", "app", "x"])
    write("libs/a/a.gpr", 'with "../../libs/b/b.gpr";')
    checks.ok("dependency cycle" in invoke(root, "--run", "build", "--all", fails=True))
    checks.ok(len((root / "ran").read_text().splitlines()) == 6)
    (root / "libs/a/a.gpr").unlink()
    checks.ok("missing project" in invoke(root, fails=True))


if __name__ == "__main__":
    oracle()
    with tempfile.TemporaryDirectory() as work:
        snapshots(Path(work))
    checks.passed("impact checks")
