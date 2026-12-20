"""Exercise the actual process interface in a disposable directory."""
from pathlib import Path
import subprocess
import tempfile

exe = Path("obj/tests/fsf/host_tests").resolve()
with tempfile.TemporaryDirectory() as directory:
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
