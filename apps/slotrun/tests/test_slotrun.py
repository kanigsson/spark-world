"""Exercise the public CLI against real child processes and OS locks."""
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tools"))
import clitest

app = Path(__file__).resolve().parents[1]
exe = "slotrun.exe" if os.name == "nt" else "slotrun"
runner = clitest.binary("SLOTRUN", app / "bin" / exe)
checks = clitest.Checks()
python = sys.executable
sleep = [python, "-c", "import time; time.sleep(15)"]


def wait_for(predicate):
    deadline = time.monotonic() + 5
    while not predicate():
        assert time.monotonic() < deadline, "supervisor made no progress"
        time.sleep(0.01)


def events(path):
    return [json.loads(line) for line in path.read_text().splitlines()]


def run(*args, code=0, **kwargs):
    p = subprocess.run([runner, *args], capture_output=True, timeout=6, **kwargs)
    checks.ok(p.returncode == code, (args, p))
    return p


def completed(path, reason, code=0, started=True):
    records = events(path)
    checks.ok(records[:-1] == ([{"event": "started"}] if started else []), records)
    last = records[-1]
    checks.ok(last["event"] == "finished" and last["reason"] == reason
              and last["code"] == code and last["cpu_seconds"] >= 0, last)


def interface(root):
    checks.ok(b"--wall" in run("--help").stdout)
    for bad in ("", "-1", "1x", "1.5", "4294967296", "18446744073709551616"):
        run("--memory", bad, "--", python, "-V", code=125)
    for options in ([], ["--"], ["--", ""]):
        run(*options, code=125)
    # Supply a valid command so a missing command cannot mask a parser bug.
    for options in (["--no-such-option", "1"], ["--parent", "0"],
                    ["--cpu", "0", "--cpu", "1"],
                    ["--status", root / "first", "--status", root / "second"]):
        run(*options, "--", python, "-V", code=125)
    run("--wall", "4294967295", "--", python, "-V")
    data = root / "input with spaces"
    data.write_bytes(b"test\n")
    values = ["", "x y", "a\\", 'b"c', '\\\\"', "end\\\\", "λ", "--wall"]
    script = ("import json,sys; print(json.dumps([sys.stdin.read(), *sys.argv[1:]]));"
              "sys.exit(17)")
    out = root / "output"
    report = root / "events"
    run("--input", data, "--output", out, "--status", report, "--",
        python, "-c", script, *values, code=17)
    checks.ok(json.loads(out.read_text()) == ["test\n", *values])
    completed(report, "exit", 17)
    run("--status", report, "--", python, "-V", code=125)
    run("--output", data, "--", python, "-V", code=125)
    checks.ok(data.read_bytes() == b"test\n")
    p = run("--", python, "-c", "import sys; sys.stdout.write(sys.stdin.read());"
            "sys.stderr.write('err')", input=b"abc")
    checks.ok((p.stdout, p.stderr) == (b"abc", b"err"))
    run("--status", root / "missing", "--", root / "absent", code=125)
    checks.ok(events(root / "missing")[-1]["reason"] == "error")
    run("--status", root / "real125", "--", python, "-c", "exit(125)", code=125)
    completed(root / "real125", "exit", 125)
    if os.name == "nt":
        output = root / "unused"
        p = run("--input", root / "absent", "--output", output, "--",
                python, "-V", code=125)
        checks.ok(b"Windows error 2" in p.stderr and not output.exists(), p)

        # A parent can exit before the runner opens its watch handle.
        with subprocess.Popen([python, "-V"], stdout=subprocess.DEVNULL) as parent:
            parent.wait(timeout=5)
            run("--parent", str(parent.pid), "--status", root / "gone",
                "--", python, "-V", code=130)
        completed(root / "gone", "parent-lost", started=False)

        # Exercise the long, quoted UTF-16 path with assertions enabled.
        arg = ("x " * 12000) + "\\"
        p = run("--", python, "-c", "import sys; print(sys.argv[1])", arg)
        checks.ok(p.stdout.decode().rstrip("\r\n") == arg)

        # Trailing slashes expand only in the forwarded command. Fill
        # exactly 32766 UTF-16 units, then exceed the limit by one.
        script = "import sys;print(len(sys.argv[1]))"
        prefix = f'"{python}" -c "{script}" "'
        room = 32766 - len(prefix.encode("utf-16-le")) // 2 - 1
        arg = "x" * (room % 2) + "\\" * (room // 2)
        p = run("--", python, "-c", script, arg)
        checks.ok(int(p.stdout) == len(arg))
        run("--", python, "-c", script, "x" + arg, code=125)


def limits(root):
    before = time.monotonic()
    run("--wall", "1", "--status", root / "wall", "--", *sleep, code=124)
    checks.ok(0.95 <= time.monotonic() - before < 5)
    completed(root / "wall", "wall")
    if os.name == "posix":
        run("--status", root / "signal", "--", python, "-c",
            "import os,signal; os.kill(os.getpid(), signal.SIGTERM)",
            code=128 + signal.SIGTERM)
        completed(root / "signal", "signal", signal.SIGTERM)
        run("--status", root / "closed", "--", python, "-c", "print('ok')",
            preexec_fn=lambda: os.close(1))
        completed(root / "closed", "exit")
        run("--", python, "-c", "exit(17)", code=17,
            preexec_fn=lambda: signal.signal(signal.SIGCHLD, signal.SIG_IGN))
    if os.name == "nt":
        # ERROR_NOT_ENOUGH_QUOTA is also a possible application exit code.
        run("--cpu", "10", "--status", root / "quota", "--",
            "cmd.exe", "/c", "exit", "1816", code=1816 % 256)
        completed(root / "quota", "exit", 1816)
        # Verify actual Job Object enforcement against an unrestricted run.
        allocate = """
try:
    bytearray(192 * 2**20)
except MemoryError:
    raise SystemExit(19)
"""
        run("--", python, "-c", allocate)
        run("--memory", "128", "--", python, "-c", allocate, code=19)
        run("--cpu", "1", "--wall", "5", "--status", root / "cpu", "--",
            python, "-c", "while True: pass", code=124)
        result = events(root / "cpu")[-1]
        checks.ok(result["reason"] == "cpu" and result["cpu_seconds"] >= 1, result)
    if sys.platform.startswith("linux"):
        p = run("--memory", "128", "--", python, "-c",
                "import resource; print(resource.getrlimit(resource.RLIMIT_AS)[0])")
        checks.ok(int(p.stdout) == 128 * 2**20)
        run("--cpu", "1", "--wall", "5", "--status", root / "cpu", "--",
            python, "-c", "while True: pass", code=124)
        completed(root / "cpu", "cpu", signal.SIGXCPU)


def shared(root):
    pool = root / "pool"
    pool.touch()
    run("--pool", pool, "--", python, "-V", code=125)
    pool.write_bytes(b"xx")

    def launch(name, *cmd, wall="0"):
        return subprocess.Popen([runner, "--pool", pool, "--wall", wall, "--status", root / name,
                                 "--cancel", root / (name + ".stop"), "--", *cmd])

    def started(name):
        log = root / name
        return log.exists() and b"started" in log.read_bytes()

    processes = {}
    try:
        for name in ("a", "b"):
            processes[name] = launch(name, *sleep)
            wait_for(lambda: started(name))
        processes["c"] = launch("c", *sleep)
        wait_for(lambda: (root / "c").exists())
        (root / "c.stop").touch()
        checks.ok(processes["c"].wait(timeout=3) == 130)
        completed(root / "c", "cancelled", started=False)
        processes["d"] = launch("d", python, "-c", "exit(7)", wall="1")
        wait_for(lambda: (root / "d").exists())
        # Waiting longer than the entire wall budget must still allow a run.
        time.sleep(1.1)
        checks.ok(not started("d") and processes["d"].poll() is None)
        (root / "a.stop").touch()
        checks.ok(processes["a"].wait(timeout=3) == 130)
        completed(root / "a", "cancelled")
        checks.ok(processes["d"].wait(timeout=3) == 7)
        completed(root / "d", "exit", 7)
        checks.ok(processes["b"].poll() is None)
    finally:
        for name, proc in processes.items():
            (root / (name + ".stop")).touch(exist_ok=True)
            proc.wait(timeout=3)


def broken_stderr(root):
    # Printing an exec error to a pipe without readers raises SIGPIPE.
    # The launch failure must still reach the supervisor.
    read_fd, write_fd = os.pipe()
    os.close(read_fd)
    with os.fdopen(write_fd, "wb") as broken:
        report = root / "broken"
        p = subprocess.run([runner, "--status", report, "--", root / "absent"],
                           stderr=broken, timeout=3)
        checks.ok(p.returncode == 125, p.returncode)
        completed(report, "error")


def moved_child(root):
    # Move the command into the supervisor's group. It must be killed
    # individually, without signalling the supervisor or leaving it blocked.
    report = root / "moved"
    script = ("import os,time; os.setpgid(0,os.getpgid(os.getppid())); "
              "print('moved', flush=True); time.sleep(3); print('survived')")
    p = run("--status", report, "--wall", "1", "--", python, "-c", script,
            start_new_session=True, code=124)
    completed(report, "wall")
    checks.ok(p.stdout == b"moved\n", p.stdout)


def exit_before_cancel(root):
    # Hold the supervisor until the command has exited and a *later*
    # cancellation is also visible. It must report the command's exit.
    report, cancel = root / "race", root / "late"
    script = "import os; print(os.getpid(), flush=True); input(); raise SystemExit(37)"
    with subprocess.Popen([runner, "--status", report, "--cancel", cancel,
                           "--", python, "-c", script],
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE) as p:
        child = int(p.stdout.readline())
        p.send_signal(signal.SIGSTOP)
        try:
            os.waitpid(p.pid, os.WUNTRACED)
            p.stdin.write(b"\n")
            p.stdin.flush()
            wait_for(lambda: Path(f"/proc/{child}/stat").read_text().split()[2] == "Z")
            cancel.touch()
        finally:
            p.send_signal(signal.SIGCONT)
        checks.ok(p.wait(timeout=3) == 37)
    completed(report, "exit", 37)


def process_gone(pid):
    if os.name != "nt":
        return not Path("/proc", str(pid)).exists()

    # On Windows a terminated process may still have open handles.
    import ctypes
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.restype = ctypes.c_void_p
    handle = kernel.OpenProcess(0x100000, False, pid)  # SYNCHRONIZE
    if not handle:
        return ctypes.get_last_error() == 87  # ERROR_INVALID_PARAMETER
    try:
        return kernel.WaitForSingleObject(ctypes.c_void_p(handle), 0) == 0
    finally:
        kernel.CloseHandle(ctypes.c_void_p(handle))


def cleanup(root):
    # The watched client exits with both the command and its child alive.
    ready = root / "ready"
    report = root / "lost"
    script = ("import os,subprocess,sys,time; from pathlib import Path; "
              "p=subprocess.Popen([sys.executable,'-c','import time;time.sleep(15)']); "
              "Path(sys.argv[1]).write_text(f'{os.getpid()} {p.pid}'); time.sleep(15)")
    client = """
import os, subprocess, sys, time
from pathlib import Path
p = subprocess.Popen([sys.argv[1], '--parent', str(os.getpid()), *sys.argv[2:]])
ready = Path(sys.argv[-1])
while not ready.exists() or not ready.stat().st_size:
    assert p.poll() is None
    time.sleep(0.01)
"""
    p = subprocess.run([python, "-c", client, runner, "--status", report,
                        "--", python, "-c", script, ready],
                       capture_output=True, timeout=6)
    checks.ok(p.returncode == 0, p)
    wait_for(lambda: report.exists() and b"finished" in report.read_bytes())
    completed(report, "parent-lost")
    pids = ready.read_text().split()
    checks.ok(len(pids) == 2)
    for pid in pids:
        checks.ok(process_gone(int(pid)), pid)

    if os.name == "nt":
        # No supervisor cleanup runs after TerminateProcess. The last job
        # handle must die with the runner, and its slot must be reusable.
        pool, ready = root / "single", root / "forced"
        pool.write_bytes(b"x")
        with subprocess.Popen([runner, "--pool", pool, "--", python, "-c",
                               script, ready]) as proc:
            try:
                wait_for(lambda: ready.exists() and len(ready.read_text().split()) == 2)
                pids = list(map(int, ready.read_text().split()))
            finally:
                proc.kill()
                proc.wait(timeout=3)
        wait_for(lambda: all(process_gone(pid) for pid in pids))
        run("--pool", pool, "--", python, "-V")


def terminate(root):
    proc = subprocess.Popen([runner, "--status", root / "term", "--", *sleep])
    wait_for(lambda: (root / "term").exists() and events(root / "term"))
    proc.terminate()
    checks.ok(proc.wait(timeout=3) == 130)
    completed(root / "term", "cancelled")


with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    interface(root)
    limits(root)
    shared(root)
    if sys.platform.startswith("linux"):
        broken_stderr(root)
        moved_child(root)
        exit_before_cancel(root)
        terminate(root)
    if os.name == "nt" or sys.platform.startswith("linux"):
        cleanup(root)
checks.passed("slotrun checks")
