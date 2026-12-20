"""A short pipe read must return before the producer closes its end."""
import fcntl
import os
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

# A short positive write followed by EAGAIN must preserve the count.

read_fd, write_fd = os.pipe()
try:
    assert fcntl.fcntl(write_fd, fcntl.F_SETPIPE_SZ, 4096) == 4096
    os.set_blocking(write_fd, False)
    subprocess.run([exe, "partial"], stdout=write_fd, check=True, timeout=5)
    assert os.read(read_fd, 4096) == b"#" * 4096
finally:
    os.close(read_fd)
    os.close(write_fd)
