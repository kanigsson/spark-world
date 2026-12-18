"""Stage the guide and selected evidence, then build the GitHub Pages site."""

from pathlib import Path
import os
import re
import shutil
import subprocess
import sys
from urllib.parse import urlsplit

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
DOCS = HERE / ".build" / "docs"
PATTERNS = ROOT / "experiments/proof_patterns"
FRONTIERS = ROOT / "experiments/proof_frontiers"
PAGES = {
    ROOT / "docs/PROOF_GUIDE.md": Path("index.md"),
    ROOT / "docs/PROOF_SPECIFICATIONS.md": Path("specifications.md"),
    ROOT / "docs/PROOF_NOTES.md": Path("notes.md"),
    ROOT / "docs/PROOF_SORTING.md": Path("sorting.md"),
    PATTERNS / "README.md": Path("evidence/index.md"),
    **{
        PATTERNS / f"{name}.md": Path(f"evidence/{name.lower()}.md")
        for name in (
            "API",
            "REPLACE",
            "COPY",
            "REVERSE",
            "SORTED",
            "CAPACITY",
            "PREFIX",
            "PERMUTATIONS",
        )
    },
    FRONTIERS / "GUIDANCE.md": Path("evidence/guidance.md"),
    FRONTIERS / "guidance.html": Path("evidence/guidance.html"),
}


def stage(source, destination, revision):
    """Rewrite repository-relative inline links before MkDocs resolves them."""

    def link(match):
        href = match[1]
        url = urlsplit(href)
        if url.scheme or not url.path:
            return match[0]
        target = (source.parent / url.path).resolve()
        path = target.relative_to(ROOT)
        if not target.exists():
            raise ValueError(f"{source}: missing link target {href}")
        if target in PAGES:
            new = os.path.relpath(PAGES[target], destination.parent)
        else:
            kind = "tree" if target.is_dir() else "blob"
            new = f"https://github.com/kanigsson/spark-world/{kind}/{revision}/{path}"
        return f"]({new}{href[len(url.path):]})"

    result = DOCS / destination
    result.parent.mkdir(parents=True, exist_ok=True)
    if source.suffix == ".html":
        shutil.copyfile(source, result)
        return
    text = source.read_text(encoding="utf-8")
    result.write_text(re.sub(r"\]\(([^)\s]+)\)", link, text), encoding="utf-8")


def main():
    revision = subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True
    ).strip()
    if DOCS.exists():
        shutil.rmtree(DOCS)
    for source, destination in PAGES.items():
        stage(source, destination, revision)
    shutil.copyfile(HERE / "guide.css", DOCS / "guide.css")
    shutil.copytree(HERE / "fonts", DOCS / "fonts")
    subprocess.run([sys.executable, "-m", "mkdocs", "build"], cwd=HERE, check=True)


if __name__ == "__main__":
    main()
