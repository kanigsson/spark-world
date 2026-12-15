"""Emit solver-free Ada, and compare its observation stream in order."""

from pathlib import Path
import subprocess
import re
import shlex
from itertools import zip_longest
from lower import key, params
from model import decode, leaves


class Mismatch(ValueError):
    pass


def ada(value, t):
    if isinstance(t, dict):
        return "(" + ", ".join(f"{k} => {ada(value[k],v)}" for k, v in t.items()) + ")"
    if t.literals:
        return t.literals[value]
    return str(value)


def observe(expr, t):
    if isinstance(t, dict):
        return ' & " " & '.join(
            observe(f"{expr} ({k})" if isinstance(k, int) else f"{expr}.{k}", v)
            for k, v in t.items()
        )
    return f"Integer'Image ({t.name}'Pos ({expr}))" if t.literals else f"{expr}'Image"


def numbers(value):
    return " ".join(map(str, leaves(value)))


def emit(m, frames, folder, init_failure=None):
    p = m.project
    api = m.api
    units = {api, "Ada.Text_IO"}
    body = []
    decls = []
    expected = []
    if m.environment:
        units.update(m.environment.support(folder))
    if m.constructor:
        typ = m.object_type.p_fully_qualified_name
        decls.append(f"Object : {typ} := {api}.{m.cfg['constructor']};")
        units.add(api + ".Snapshot")
        (folder / (api.lower() + "-snapshot.adb")).write_text(
            f"function {api}.Snapshot (X : {typ}) return String is\nbegin\n"
            f"   return {observe('X',m.types['$object'])};\nend {api}.Snapshot;\n"
        )
    for d in m.globals:
        units.add(key(d).rsplit(".", 1)[0])

    def report(label, expression, value):
        body.append(f'Put_Line ("{label} " & {expression});')
        expected.append(f"{label} {numbers(value)}")

    def state(image):
        for k, t in m.types.items():
            report(k, api + ".Snapshot (Object)" if k == "$object" else observe(k, t), image[k])
        if m.invariant:
            body.append(f"pragma Assert ({key(m.invariant)});")

    initial = decode(m.initial, lambda x: x)
    if m.arbitrary and frames:
        initial = frames[0]["before"]
        for k, v in initial.items():
            if k == "$object":
                raise ValueError("arbitrary private object requires an Ada initializer")
            body.append(f"{k} := {ada(v,m.types[k])};")
    if not init_failure or init_failure[0] == "invariant":
        state(initial)
    for i, f in enumerate(frames, 1):
        d = m.operations[f["operation"]]
        call = key(d)
        actuals = []
        after = []
        for k, mode, decl in params(d):
            t = p.typ(decl)
            if k == m.objects.get(f["operation"]):
                actuals.append("Object")
            elif mode == "in":
                arg = ada(f["args"][k], t)
                if "(" in f["operation"]:
                    typ = decl.p_fully_qualified_name
                    if not typ.lower().startswith(("standard.", api.lower() + ".")):
                        units.add(typ.rsplit(".", 1)[0])
                    arg = typ + "'(" + arg + ")"
                actuals.append(arg)
            else:
                var = f"Arg_{i}_{len(actuals)}"
                init = " := " + ada(f["args"][k], t) if mode == "in out" else ""
                decls.append(f"{var} : {decl.p_fully_qualified_name}{init};")
                actuals.append(var)
                after.append((k, observe(var, t), f["outputs"][k]))
        if actuals:
            call += " (" + ", ".join(actuals) + ")"
        ret = d.f_subp_spec.f_subp_returns
        if ret:
            name = f"Result_{i}"
            t = ret.p_designated_type_decl
            decls.append(f"{name} : {t.p_fully_qualified_name};")
            call = name + " := " + call
            after.append(("result", observe(name, p.typ(t)), f["result"]))
        if m.observer:
            t = p.typ(m.observer.f_subp_spec.f_subp_returns.p_designated_type_decl)
            expr = observe(key(m.observer), t)
            report("before", expr, f["observations"][0])
        body.append(f'Put_Line ("call {i}");')
        expected.append(f"call {i}")
        if m.environment:
            lines, events = m.environment.wrap(f, call + ";")
            body.extend(lines)
            expected.extend(events)
        else:
            body.append(call + ";")
        if f["failure"] and not m.environment and f["failure"][0] != "invariant":
            break
        for item in after:
            report(*item)
        if m.environment:
            for k, t in m.types.items():
                report(k, observe(k, t), f["after"][k])
            report("after", expr, f["observations"][1])
            body.append(m.environment.assertion(f))
        else:
            state(f["after"])
        if f["target"]:
            body.append(f"pragma Assert ({m.target});")
    source = "".join(f"with {unit};\n" for unit in sorted(units))
    source += f"use Ada.Text_IO; use {api};\nprocedure Reproduce is\n"
    source += "".join(f"   {line}\n" for line in decls) + "begin\n"
    source += "".join(f"   {line}\n" for line in (body or ["null;"])) + "end Reproduce;\n"
    (folder / "reproduce.adb").write_text(source)
    project = Path(m.cfg["project"]).resolve()
    (folder / "replay.gpr").write_text(
        f"""project Replay extends "{project}" is
   for Source_Dirs use (".");
   for Main use ("reproduce.adb");
   for Object_Dir use "build";
   for Exec_Dir use "build";
end Replay;
"""
    )
    return expected


def replay(m, frames, folder, init_failure=None):
    expected = emit(m, frames, folder, init_failure)
    args = [
        "gprbuild",
        "-q",
        "-p",
        "-P",
        "replay.gpr",
        *[f"-X{k}={v}" for k, v in m.cfg.get("scenario", {}).items()],
        "-cargs:Ada",
        "-gnat2022",
        "-gnata",
        "-gnato",
    ]
    (folder / "run.sh").write_text(
        'set -e\ncd "$(dirname "$0")"\n' + shlex.join(args) + "\n./build/reproduce\n"
    )
    result = subprocess.run(args, cwd=folder, text=True, capture_output=True, timeout=60)
    if result.returncode:
        raise Mismatch("Ada build failed " + result.stderr + result.stdout)
    r = subprocess.run(
        ["./build/reproduce"], cwd=folder, text=True, capture_output=True, timeout=10
    )
    (folder / "ada.log").write_text(r.stdout + r.stderr)
    for i, (exp, line) in enumerate(zip_longest(expected, r.stdout.splitlines()), 1):
        if exp is None or line is None or exp.split() != line.split():
            raise Mismatch(f"observation {i} expected {exp!r}, got {line!r} {r.stderr}")
    failure = init_failure or (frames and frames[-1]["failure"])
    if failure:
        kind, loc = failure
        exc = (
            "CONSTRAINT_ERROR"
            if kind in ("overflow", "index", "range", "division")
            else "ASSERTION_ERROR"
        )
        diagnostic = r.stderr.lower()
        if kind in ("invariant", "postcondition after restart", "program_exit"):
            # GNAT does not execute Program_Exit. The independent assertion
            # belongs to the generated driver and follows the durable view.
            matches = "reproduce.adb:" in diagnostic
        elif kind.startswith("precondition "):
            # GNAT reports the callee's contract, the model the call site.
            matches = "failed precondition" in diagnostic
        else:
            line = loc.rsplit(":", 1)[0].lower()
            matches = bool(re.search(re.escape(line) + r"(?![0-9])", diagnostic))
            if kind in ("range", "index", "overflow", "division"):
                matches = matches and kind in diagnostic
            if kind == "type invariant":
                matches = matches and "failed invariant" in diagnostic
            if kind == "postcondition":
                matches = matches and "failed postcondition" in diagnostic
        if not r.returncode or exc not in r.stderr or not matches:
            raise Mismatch(f"expected {kind} at {loc}, got {r.stderr or 'normal return'}")
    elif r.returncode:
        raise Mismatch("unexpected failure " + r.stderr)
    return "matched"
