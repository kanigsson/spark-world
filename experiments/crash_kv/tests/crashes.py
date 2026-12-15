#!/usr/bin/env python3
"""Run the actual Ada protocols in child processes; 77 is an injected power cut."""
from pathlib import Path
import itertools
import os
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
counts = dict(operations=0, client_crashes=0, put_crashes=0, recovery_crashes=0, restarts=0)
with tempfile.TemporaryDirectory(prefix='crash-kv-') as tmp:
    image = Path(tmp) / 'disk'
    for backend in ('shadow', 'journal'):
        executable = ROOT / 'bin' / backend / 'driver'
        def run(snapshot, args=(), cut=-1):
            image.write_bytes(snapshot)
            env = dict(os.environ, KV_IMAGE=str(image), KV_CUT=str(cut))
            result = subprocess.run([str(executable), *map(str, args)], env=env,
                                    capture_output=True, text=True)
            assert result.returncode in (0, 77), (backend, args, cut, result.stderr)
            state = tuple(map(int, result.stdout.split())) if result.returncode == 0 else None
            return result.returncode, image.read_bytes(), state
        def read(snapshot):
            code, _, state = run(snapshot)
            assert code == 0
            counts['restarts'] += 1
            return state
        crashed_images = {}
        def check(snapshot, args, after, counter):
            before = read(snapshot)
            counts['operations'] += 1
            for cut in range(20):
                code, disk, state = run(snapshot, args, cut)
                if code == 0:
                    assert state == after and read(disk) == after, (backend, before, args, state)
                    return disk
                recovered = read(disk)
                assert recovered in (before, after), (backend, args, before, after, recovered)
                counts[counter] += 1
                crashed_images[disk] = recovered
            raise AssertionError('cut bound too small')

        for before in itertools.product((0, 1, 7), repeat=3):
            snapshot = b'0\n' * 10
            for key, value in enumerate(before, 1):
                _, snapshot, _ = run(snapshot, (key, value))
            assert read(snapshot) == before
            for key, value in itertools.product(range(1, 4), (0, 1, 7)):
                after = list(before)
                after[key - 1] = value
                check(snapshot, (key, value), tuple(after), 'put_crashes')

        # Chain the completed snapshots. On the journal backend every
        # following call must checkpoint the previous entry before reuse.
        _, snapshot, _ = run(b'0\n' * 10, ('commit', 7, 7, 7))
        for args, after in [
            (('replace', 1, 5), (5, 7, 7)),
            (('swap', 1, 2), (7, 5, 7)),
            (('swap', 2, 2), (7, 5, 7)),
            (('transfer', 1, 2, 2), (5, 7, 7)),
            (('batch', 1, 0, 3, 4, 3, 6), (0, 7, 6)),
            (('batch',), (0, 7, 6)),
            ((2, 0), (0, 0, 6)),
            (('commit', 7, 1, 0), (7, 1, 0)),
        ]:
            snapshot = check(snapshot, args, after, 'client_crashes')
        for disk, expected in crashed_images.items():
            for cut in range(10):
                code, recovered_disk, state = run(disk, ('recover',), cut)
                assert read(recovered_disk) == expected
                # Restart recovery after its own crash; then repeat to test idempotence.
                _, stable, state = run(recovered_disk, ('recover',))
                assert state == expected
                _, stable2, state = run(stable, ('recover',))
                assert state == expected and stable2 == stable
                if code == 0:
                    break
                counts['recovery_crashes'] += 1
            else:
                raise AssertionError('recovery cut bound too small')
        print(backend, 'distinct crash images:', len(crashed_images), flush=True)
print(counts)
