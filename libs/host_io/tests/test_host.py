"""Exercise the actual process interface in a disposable directory."""
from pathlib import Path
import os
import resource
import subprocess
import tempfile

exe = Path("obj/tests/fsf/host_tests").resolve()
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    sample = root / "sample"
    sample.write_bytes(b"abc")
    sample.chmod(0o640)
    os.utime(sample, ns=(0, 1_234_567_899_999))
    (root / "link").symlink_to("sample")
    (root / "dangling").symlink_to("absent")
    tree = root / "tree"
    (tree / "sub").mkdir(parents=True)
    (tree / "sub" / "leaf").touch()
    (tree / ".hidden").touch()
    (tree / "cycle").symlink_to(".")
    (root / "treelink").symlink_to("tree")
    # Write both streams beyond pipe capacity before consuming stdin.
    (root / "duplex.py").write_text(
        "import sys\n"
        "sys.stderr.buffer.write(b'e' * 196608)\n"
        "sys.stdout.buffer.write(b'o' * 196608)\n"
        "sys.stdout.buffer.write(sys.stdin.buffer.read())\n"
        "sys.exit(19)\n"
    )
    run = subprocess.run(
        [exe, "", "1234567", "abc123"], cwd=directory,
        env={b"WORLD_EMPTY": b"", b"WORLD_LONG": b"12345678", b"WORLD_RAW": b"x\xff"},
        input=b"abc\n\nabcde\r\nz", capture_output=True,
        timeout=15,
    )
    print(run.stdout.decode(), end="")
    assert run.stderr == b"diagnostic\n", run.stderr
    assert run.stdout.startswith(b"  -42\n"), run.stdout
    assert run.returncode == 17, run.returncode
    assert (root / "copy").read_bytes() == (root / "name").read_bytes()
    assert (root / "empty").read_bytes() == b""
    assert (tree / "another").read_bytes() == b"abc"
    assert not (root / "failed").exists()

    subprocess.run(
        [exe.with_name("exhaustion")], cwd=directory, check=True, timeout=5,
        preexec_fn=lambda: resource.setrlimit(resource.RLIMIT_NOFILE, (8, 8)),
    )
