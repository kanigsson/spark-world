"""A short pipe read must return before the producer closes its end."""
import select
import subprocess

exe = "obj/tests/fsf/transfer_test"
with subprocess.Popen([exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as p:
    p.stdin.write(b"\x00x")
    p.stdin.flush()
    assert select.select([p.stdout], [], [], 5)[0]
    assert p.stdout.read(2) == b"\x00x"
    data = bytes(range(256)) * 1024
    out, _ = p.communicate(data, timeout=10)
    assert p.returncode == 0
    assert out == data + b"x" * 131080
