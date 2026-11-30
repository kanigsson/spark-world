#!/usr/bin/env python3
"""Run from experiments/BWT; freshly time and compare all cached corpus prefixes.

Drivers report the minimum of three repetitions, excluding file I/O.
The runner pins all children to one CPU and lifts the Ada stack limit.
"""
import csv
import hashlib
import os
from pathlib import Path
import resource
import subprocess
import sys

resource.setrlimit(resource.RLIMIT_STACK, (resource.RLIM_INFINITY, resource.RLIM_INFINITY))
os.sched_setaffinity(0, {min(os.sched_getaffinity(0))})
ada = 'bin/bench/bwt_file'
ref = 'obj/reference/ref'
out = Path('obj/reference/output')
out.mkdir(exist_ok=True)
writer = csv.writer(sys.stdout)
writer.writerow(['size', 'file', 'sha256', 'op', 'seconds', 'check'])
corpora = Path(sys.argv[1]) if len(sys.argv) > 1 else Path('obj/corpora')
sizes = sys.argv[2:] or ['1048576', '4194304']
for size in sizes:
    for source in sorted((corpora / size).iterdir()):
        if not source.is_file():
            continue
        digest = hashlib.sha256(source.read_bytes()).hexdigest()
        times = {}
        def run(op, binary, inp, record=True):
            dest = out / op
            elapsed = float(subprocess.check_output(
                [binary, op, str(inp), str(dest), '3'], text=True))
            if record:
                times[op] = elapsed
            return dest.read_bytes()
        original = source.read_bytes()
        ce = run('ce', ada, source)
        # bzip2 uses bit 21 as a bucket marker and cannot sort 4 MiB.
        bz = run('bz', ref, source) if len(original) < 2**21 else None
        ss = run('saisss', ref, source)
        be = run('be', ada, source)
        bb = run('bbwt', ref, source)
        run('sais', ref, source)
        assert ce[4:] == ss[4:], source
        if bz is not None:
            assert ce[4:] == bz[4:], source
        assert be == bb, source
        assert run('cd', ada, out / 'ce') == original, source
        assert run('bd', ada, out / 'be') == original, source
        assert run('unbwt', ref, out / 'sais') == original, source
        assert run('unbbwt', ref, out / 'bbwt') == original, source
        for op, seconds in times.items():
            check = 'same'
            if op in ('bz', 'saisss') and (bz if op == 'bz' else ss)[:4] != ce[:4]:
                # Equal cyclic rows can select different primary indices.
                assert run('cd', ada, out / op, record=False) == original, source
                check = 'same-column; alternate-primary-roundtrip'
            writer.writerow([len(original), source.name, digest, op, seconds, check])
        sys.stdout.flush()
