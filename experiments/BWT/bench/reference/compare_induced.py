#!/usr/bin/env python3
"""Compare doubling, the induced prototype and the pinned C++ BBWT reference.

Run from experiments/BWT after building all three drivers. Optional arguments:
DOUBLING INDUCED REFERENCE CORPORA [SIZE ...]. Prints CSV; checks exact columns
and decodes each result with both the existing SPARK and C++ inverses.
"""
import csv
import hashlib
import os
from pathlib import Path
import resource
import subprocess
import sys
import tempfile

defaults = ['bin/bench/bwt_file', 'bin/bench/induced_file',
            'obj/reference/ref', 'obj/corpora']
args = sys.argv[1:]
doubling, induced, reference, corpus = (args + defaults[len(args):])[:4]
sizes = args[4:] or ['1048576', '4194304']
resource.setrlimit(resource.RLIMIT_STACK, (resource.RLIM_INFINITY, resource.RLIM_INFINITY))
os.sched_setaffinity(0, {min(os.sched_getaffinity(0))})
writer = csv.writer(sys.stdout)
writer.writerow(['size', 'file', 'sha256', 'doubling', 'induced', 'reference',
                 'speedup', 'induced/reference', 'check'])
with tempfile.TemporaryDirectory(prefix='bwt-induced-') as temporary:
    output = Path(temporary)
    sequence = 0
    for size in sizes:
        for source in sorted((Path(corpus) / size).iterdir()):
            if not source.is_file():
                continue
            original = source.read_bytes()
            binaries = [('doubling', doubling, 'be'), ('induced', induced, 'be'),
                        ('reference', reference, 'bbwt')]
            # Rotate who runs first, and alternate direction across batches.
            offset = sequence % 3
            binaries = binaries[offset:] + binaries[:offset]
            if (sequence // 3) % 2:
                binaries.reverse()
            sequence += 1
            times = {}
            for label, binary, operation in binaries:
                times[label] = float(subprocess.check_output(
                    [binary, operation, str(source), str(output / label), '3'], text=True))
            column = (output / 'induced').read_bytes()
            assert column == (output / 'doubling').read_bytes(), source
            assert column == (output / 'reference').read_bytes(), source
            for binary, operation in [(doubling, 'bd'), (reference, 'unbbwt')]:
                subprocess.check_output([binary, operation, str(output / 'induced'),
                                         str(output / 'decoded'), '1'], text=True)
                assert (output / 'decoded').read_bytes() == original, source
            writer.writerow([len(original), source.name, hashlib.sha256(original).hexdigest(),
                             times['doubling'], times['induced'], times['reference'],
                             times['doubling'] / times['induced'],
                             times['induced'] / times['reference'], 'identical; roundtrip'])
            sys.stdout.flush()
