#!/usr/bin/env python3
"""Each isolated mutation must fail a specific crash obligation, not just exit nonzero."""
from pathlib import Path
import argparse
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument('--prover', required=True)
args = parser.parse_args()
prover = str(Path(args.prover).resolve())
for mutation, backend in [('early_publish', 'shadow'), ('early_clear', 'journal'),
                          ('missing_write_frame', 'shadow'), ('weak_checkpoint', 'journal')]:
    with tempfile.TemporaryDirectory(prefix='crash-kv-negative-') as tmp:
        dst = Path(tmp) / 'experiment'
        shutil.copytree(root, dst, ignore=shutil.ignore_patterns('obj', 'proof', 'bin', 'local.mk'))
        body = dst / backend / 'store.adb'
        s = body.read_text()
        if mutation == 'early_publish':
            s = s.replace('         Device.Write (1, 1);\n', '')
            s = s.replace('         Device.Write (5, Target (1));',
                          '         Device.Write (1, 1);\n         Device.Write (5, Target (1));')
        elif mutation == 'early_clear':
            s = s.replace('         Device.Write (1, 0);\n', '')
            s = s.replace('         Device.Write (Device.D (2) + 3, Device.D (3));',
                          '         Device.Write (1, 0);\n         Device.Write (Device.D (2) + 3, Device.D (3));')
        elif mutation == 'weak_checkpoint':
            s = s.replace(" and Device.D (1) = 0", '')
        else:
            spec = dst / 'src/device.ads'
            spec.write_text(spec.read_text().replace(
                "Program_Exit => D = D'Old or D = D'Old'Update (A => V);",
                "Program_Exit => D (A) = V or D (A) = D'Old (A);"))
        body.write_text(s)
        result = subprocess.run([prover, '-P', str(dst / 'crash_kv.gpr'),
                                 '-XBACKEND=' + backend, '--level=2', '-j4', '-u', 'store.adb'],
                                capture_output=True, text=True)
        output = result.stdout + result.stderr
        assert result.returncode != 0 and 'program exit postcondition might fail' in output, output
        print(mutation + ': rejected by crash contract', flush=True)
