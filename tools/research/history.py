"""Index individual cold GNATprove observations, including their raw reports."""

from contextlib import closing
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import platform
import sqlite3
import tempfile
import zlib

from . import gnat


def now():
    return datetime.now(timezone.utc).isoformat()


def identity(tool):
    return {k: tool[k] for k in ("version", "runtime", "sha256", "sparklib")}


def signature(tool, host, sources, flags, rep):
    # Installation order, checkout revision and report formatting can change
    # independently of the proof. A smoke test has its own repetition (zero).
    return dict(tool=identity(tool), host=host, sources=sources, flags=flags, rep=rep)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def inputs(folder):
    return {
        str(p.relative_to(folder)): gnat.digest(p)
        for p in folder.rglob("*")
        if p.is_file() and p.suffix in (".ads", ".adb", ".gpr")
    }


def reusable(run):
    return run["status"] == "pass" or (
        run["status"] in ("open", "unproved")
        and bool(run["failures"])
        and all(f["reason"] == "steps" for f in run["failures"])
    )


class Store:
    def __init__(self, path):
        self.path = path
        with closing(self.connect()) as db:
            db.executescript(
                """
                CREATE TABLE IF NOT EXISTS observations (
                    id INTEGER PRIMARY KEY, key TEXT NOT NULL, spec TEXT NOT NULL,
                    origin TEXT NOT NULL, measured TEXT NOT NULL, status TEXT NOT NULL,
                    checksum TEXT, evidence BLOB
                );
                CREATE INDEX IF NOT EXISTS lookup ON observations(key, id);
            """
            )

    def connect(self):
        return sqlite3.connect(self.path, timeout=60)

    def save(self, spec, folder, run, measured):
        # A failed refresh supersedes an older pass. Never serve it as a hit.
        blob = None
        if reusable(run):
            paths = [
                folder / "log",
                *folder.rglob("*.spark"),
                *folder.rglob("gnatprove.out"),
            ]
            if not any(p.suffix == ".spark" for p in paths):
                raise ValueError("no proof report")
            files = {str(p.relative_to(folder)): p.read_text() for p in paths}
            raw = {k: run[k] for k in ("exit", "wall", "cpu", "peak_kib")}
            blob = zlib.compress(json.dumps([raw, files]).encode(), level=3)
        description = json.dumps(spec, sort_keys=True)
        with closing(self.connect()) as db, db:
            return db.execute(
                "INSERT INTO observations(key,spec,origin,measured,status,checksum,evidence) VALUES(?,?,?,?,?,?,?)",
                (
                    digest(description.encode()),
                    description,
                    str(folder),
                    measured,
                    run["status"],
                    digest(blob) if blob else None,
                    blob,
                ),
            ).lastrowid

    def restore(self, spec, folder):
        key = digest(json.dumps(spec, sort_keys=True).encode())
        with closing(self.connect()) as db:
            row = db.execute(
                "SELECT id,origin,measured,checksum,evidence FROM observations WHERE key=? ORDER BY measured DESC, id DESC LIMIT 1",
                (key,),
            ).fetchone()
        if not row or row[-1] is None:
            return None
        number, origin, when, checksum, blob = row
        if digest(blob) != checksum:
            raise ValueError(f"damaged proof observation {number}")
        raw, files = json.loads(zlib.decompress(blob))
        for name, content in files.items():
            p = Path(name)
            if name != "log" and (
                p.parts[:1] != ("obj",)
                or ".." in p.parts
                or (p.name != "gnatprove.out" and p.suffix != ".spark")
            ):
                raise ValueError(f"unexpected proof artifact {name}")
            target = folder / p
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(content)
        return dict(raw, observation=number, origin=origin, measured=when, reused=True)


def measure(folder, tool, flags, rep, validate):
    """Run the experiment's current report validator for both old and new data."""
    command = [tool["exe"], *flags]
    run = None
    if STORE:
        spec = signature(tool, platform.uname()._asdict(), inputs(folder), flags, rep)
        if not os.environ.get("SPARK_WORLD_FRESH"):
            run = STORE.restore(spec, folder)
    if run is None and tool.get("historical"):
        return dict(
            folder=folder.name,
            command=command,
            status="error",
            missing=True,
            detail="no matching evidence for historical installation",
        )
    if run is None:
        when = now()
        run = gnat.run_proof(folder, command)
        run.update(measured=when, reused=False)
    run.update(folder=folder.name, command=command)
    try:
        validate(run)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        run.update(status="error", detail=str(exc))
    if STORE and not run["reused"]:
        run["observation"] = STORE.save(spec, folder, run, run["measured"])
    return run


def seed(store, folder):
    """Import trusted local replay output. Validate reports again on first use."""
    data = json.loads((folder / "results.json").read_text())
    count = 0
    for key, tool in data["tools"].items():
        runs = [r for r in data["runs"] + data.get("controls", []) if r["tool"] == key]
        if "smoke" in tool:
            runs.append(tool["smoke"])
        for r in runs:
            if r.get("reused") or not reusable(r):
                continue
            trial = folder / r["folder"]
            if trial.parent != folder or r["command"][0] != tool["exe"]:
                raise ValueError("unexpected trial or tool")
            expected = r.get("sources")
            if expected is None:
                prefix = "experiments/proof_patterns/"
                expected = {
                    k.removeprefix(prefix): v
                    for k, v in data["inputs"][r["variant"]].items()
                    if k.startswith(prefix + "src/") or k == prefix + "patterns.gpr"
                }
            if not expected or expected != inputs(trial):
                raise ValueError(f"source mismatch in {trial}")
            spec = signature(tool, data["host"], expected, r["command"][1:], r["rep"])
            if not (trial / "log").is_file():
                raise ValueError(f"missing log in {trial}")
            store.save(spec, trial, r, r.get("measured", data["start"]))
            count += 1
    return count


# Project-local Make targets stay cold. Only the common driver opts in.
STORE = (
    Store(os.environ["SPARK_WORLD_HISTORY"])
    if os.environ.get("SPARK_WORLD_HISTORY")
    else None
)


def tools(provers):
    """Keep historical distributions even if the installation was replaced."""
    live = [gnat.identify(exe) for exe in provers]
    archived = []
    if filename := os.environ.get("SPARK_WORLD_BASELINE"):
        old = json.loads(Path(filename).read_text())["tools"]
        for entry in old.values():
            if "unsupported" in entry:
                continue
            if any(
                identity(t) == identity(entry) for t in live if "unsupported" not in t
            ):
                continue
            entry.pop("smoke", None)
            archived.append(dict(entry, historical=True))
    return {str(i): tool for i, tool in enumerate(archived + live, 1)}


def output(prefix):
    if location := os.environ.get("SPARK_WORLD_OUTPUT"):
        return Path(location)
    return Path(tempfile.mkdtemp(prefix=prefix))


def policy():
    if STORE and not os.environ.get("SPARK_WORLD_FRESH"):
        return "revalidate saved reports, cold misses with GNATPROVE_CACHE unset"
    return "fresh directories, GNATPROVE_CACHE unset"
