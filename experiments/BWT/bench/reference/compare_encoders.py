#!/usr/bin/env python3
"""Compare two production bwt_file builds on the same cached corpus prefixes.

Usage: compare_encoders.py BEFORE AFTER [CORPORA [SIZE ...]] > comparison.csv
Times are the minimum of three repetitions; bytes must match exactly,
including the classical primary index. Run from experiments/BWT.
"""
import csv
import hashlib
import os
from pathlib import Path
import resource
import subprocess
import sys
import tempfile

before, after = sys.argv[1:3]
corpora = Path(sys.argv[3]) if len(sys.argv) > 3 else Path('obj/corpora')
sizes = sys.argv[4:] or ['1048576', '4194304']
resource.setrlimit(resource.RLIMIT_STACK, (resource.RLIM_INFINITY, resource.RLIM_INFINITY))
os.sched_setaffinity(0, {min(os.sched_getaffinity(0))})
writer = csv.writer(sys.stdout)
writer.writerow(['size', 'file', 'sha256', 'op', 'before', 'after', 'speedup', 'check'])
with tempfile.TemporaryDirectory(prefix='bwt-compare-') as tmp:
    sequence = 0
    for size in sizes:
        for source in sorted((corpora / size).iterdir()):
            if not source.is_file():
                continue
            digest = hashlib.sha256(source.read_bytes()).hexdigest()
            sequence += 1
            for op in ('ce', 'be'):
                binaries = [('before', before), ('after', after)]
                if (sequence + (op == 'be')) % 2:
                    binaries.reverse()
                times = {}
                for label, binary in binaries:
                    dest = Path(tmp, label)
                    times[label] = float(subprocess.check_output(
                        [binary, op, str(source), str(dest), '3'], text=True))
                assert Path(tmp, 'before').read_bytes() == Path(tmp, 'after').read_bytes(), (source, op)
                writer.writerow([source.stat().st_size, source.name, digest, op,
                                 times['before'], times['after'],
                                 times['before'] / times['after'], 'identical'])
                sys.stdout.flush()
