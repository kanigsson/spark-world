"""Example fixtures. Mutate a disposable copy shared by extraction and Ada."""

from pathlib import Path
import shutil
import sys

KV = Path(__file__).resolve().parents[2] / "crash_kv"
sys.path.insert(0, str(KV / "scripts"))
from mutations import FAULTS, mutate


def prepare(cfg, folder, fault, capacity):
    source = Path(cfg["project"])
    root = folder / "source"
    if root.resolve().is_relative_to(source.parent.resolve()):
        raise ValueError("choose output outside the source project for a variant")
    shutil.copytree(
        source.parent,
        root,
        ignore=shutil.ignore_patterns("bin", "obj", "proof", "local.mk", "__pycache__"),
    )
    cfg["project"] = str(root / source.name)
    if capacity is not None:
        if not 2 <= capacity <= 8:
            raise ValueError("choose capacity 2..8")
        file = root / ("rings.ads" if cfg["api"] == "Rings" else "arena.ads")
        import re

        file.write_text(
            re.sub(
                r"Capacity\s*: constant := \d+;",
                f"Capacity : constant := {capacity};",
                file.read_text(),
            )
        )
    if fault in FAULTS:
        backend = FAULTS[fault]
        if backend != cfg["scenario"]["BACKEND"]:
            raise ValueError("fault does not apply to selected backend")
        file = root / backend / "store.adb"
        file.write_text(mutate(file.read_text(), fault))
    elif fault:
        file = root / "rings.adb"
        old, new = {
            "wrong_index": ("(Q.Head + 1) mod Capacity", "Q.Head"),
            "stale_value": ("mod Capacity) := V;", "mod Capacity) := 0;"),
        }[fault]
        if file.read_text().count(old) != 1:
            raise ValueError("expected one mutation site")
        file.write_text(file.read_text().replace(old, new))
