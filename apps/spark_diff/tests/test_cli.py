#!/usr/bin/env python3
"""Exercise the CLI and apply its output with independent system tools in temp dirs."""
import os
from pathlib import Path
import random
import re
import shutil
import subprocess
import tempfile

import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tools"))
import clitest

BIN = clitest.binary('DIFF_BIN', 'bin/spark-diff')
PATCH_BIN = Path(BIN).with_name('spark-patch')
checks = clitest.Checks()
check = checks.ok

def run(args, **kw):
    return subprocess.run([BIN, *args], stdout=subprocess.PIPE, stderr=subprocess.PIPE, **kw)

for tool in ('patch', 'git'):
    if not shutil.which(tool):
        raise SystemExit(f'required test tool missing: {tool}')

with tempfile.TemporaryDirectory(prefix='spark-diff-test-') as tmp:
    root = Path(tmp)
    old, new = root / 'old file', root / 'new file'

    def compare(a, b, options=(), apply=True):
        old.write_bytes(a)
        new.write_bytes(b)
        p = run([*options, str(old), str(new)])
        check(p.returncode == int(a != b), (a, b, options, p.stderr))
        check(not p.stderr, p.stderr)
        check(bool(p.stdout) == (a != b), p.stdout)
        check(old.read_bytes() == a and new.read_bytes() == b, 'CLI changed an input')
        # Every generated patch, including the empty identity patch.
        patched = subprocess.run([PATCH_BIN, str(old), '-'], input=p.stdout, capture_output=True)
        check(patched.returncode == 0 and patched.stdout == b, (a, b, p.stdout, patched))
        if a != b and apply:
            target = root / 'target'
            target.write_bytes(a)
            q = subprocess.run(['patch', '--batch', '--fuzz=0', str(target)], input=p.stdout,
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            check(q.returncode == 0 and target.read_bytes() == b, (p.stdout, q.stdout, q.stderr))
            # Explicit relative labels make the same patch consumable by git apply.
            q = run([*options, '--label', 'a/target', '--label', 'b/target', str(old), str(new)])
            target.write_bytes(a)
            g = subprocess.run(['git', 'apply', '--no-index', '--unidiff-zero', '-'], cwd=root,
                               input=q.stdout, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            check(g.returncode == 0 and target.read_bytes() == b, (q.stdout, g.stderr))
        return p

    samples = [b'', b'\n', b'x', b'x\n', b'x\r\n', b'a\nb', b'a\nb\n',
               b'\xff\n', 'α\nβ'.encode(), b' \t\r\n\n', b'---\n+++\n@@\n']
    for a in samples:
        for b in samples:
            for context in (0, 1, 3):
                compare(a, b, ['-U', str(context)])
            # With no context, hunk lengths count just the edits. Compare
            # line-level shortestness independently of either hunk placement.
            exact = compare(a, b, ['--minimal', '-U0'])
            hunks = re.findall(rb'^@@ -[0-9]+(?:,([0-9]+))? [+][0-9]+(?:,([0-9]+))? @@',
                               exact.stdout, re.M)
            observed = sum(int(n or b'1') for hunk in hunks for n in hunk)
            oracle = subprocess.run(['git', 'diff', '--no-index', '--minimal', '--numstat',
                                     str(old), str(new)], capture_output=True)
            check(oracle.returncode == int(a != b), oracle.stderr)
            expected = sum(map(int, oracle.stdout.split(b'\t')[:2])) if a != b else 0
            check(observed == expected, (a, b, observed, expected))
    # The three engines can select different retained lines on the same input.
    # Assert the actual hunk body so a flag wired to the wrong engine is visible.
    a = b'c\nc\na\nb\nc\nc\n'
    b = b'a\nc\na\nb\nb\nc\n'
    for flag, body in [
        ('--patience', b'+a\n c\n-c\n a\n b\n-c\n+b\n c\n'),
        ('--histogram', b'-c\n+a\n c\n a\n b\n-c\n+b\n c\n'),
    ]:
        p = compare(a, b, [flag])
        check(p.stdout.endswith(body), (flag, p.stdout))
        compare(b'', b'last', [flag])
        compare(b'last', b'', [flag])
    rng = random.Random(20260911)
    for i in range(200):
        a = [rng.choice([b'a\n', b'b\n', b'c\n', b'\n']) for _ in range(rng.randrange(50))]
        b = a.copy()
        for _ in range(rng.randrange(15)):
            pos = rng.randrange(len(b) + 1)
            b[pos:pos + rng.randrange(4)] = [rng.choice([b'a\n', b'd\n', b'\n'])
                                             for _ in range(rng.randrange(4))]
        compare(b''.join(a), b''.join(b), ['-U', str(rng.randrange(6))])
    compare(b'a\nb\nc\n', b'x\ny\nz\n', ['--max-distance', '0'])
    # Force exhaustion of the bounded search. The exact search still keeps
    # the shared middle line; both independent patch consumers replay it.
    p = compare(b'a\nshared\nb\n', b'x\nshared\ny\n',
                ['--max-distance', '0', '--minimal'])
    check(b' shared\n' in p.stdout and b'-shared\n' not in p.stdout, p.stdout)
    # An unrestricted Myers traceback exceeded the usual 8 MiB stack here.
    # Contract builds also evaluate the expensive ghost distance recurrence.
    if 'checks' not in Path(BIN).parts:
        # These two shortest scripts keep different copies of x. Padding
        # changes the adaptive depth while the edit distance stays at 259.
        for pad in (0, 700):
            a = b'p\n' * pad + b'a\n' * 129 + b'x\nx\n'
            b = b'p\n' * pad + b'b\n' * 129 + b'x\n'
            automatic = compare(a, b, ['--minimal', '-U0'])
            limited = compare(a, b, ['--max-distance', '256', '--minimal', '-U0'])
            deeper = compare(a, b, ['--minimal', '--max-distance', '259', '-U0'])
            check(limited.stdout != deeper.stdout, 'expected a tie in x placement')
            check(automatic.stdout == (deeper if pad else limited).stdout, pad)

        # A 2049 by 2049 traceback table must fit with an ordinary stack.
        compare(b'a\n' * 2048, b'b\n' * 2048, ['--minimal', '--max-distance', '4096'])

        old_lines = b''.join(f'a{i}\n'.encode() for i in range(2400))
        new_lines = b''.join(f'b{i}\n'.encode() for i in range(2400))
        p = compare(old_lines, new_lines, ['--minimal', '-U0'])
        check(b'@@ -1,2400 +1,2400 @@' in p.stdout, p.stdout[:160])
        # Trim cannot remove the shared middle because both ends changed.
        # The anchor tables for this input exceeded the main thread's stack.
        middle = b''.join(f'{i}\n'.encode() for i in range(180000))
        for flag in ('--patience', '--histogram'):
            compare(b'begin\n' + middle + b'end\n',
                    b'new\n' + middle + b'fin\n', [flag], apply=False)
    # Contract builds evaluate the patch's byte-selection model at every
    # byte. Exercise the same EOF transition at a tractable size there.
    long_line = b'a' * (64 if 'checks' in Path(BIN).parts else 150000)
    compare(long_line + b'\nlast', long_line + b'\nlast\n')
    # Distant changes form distinct hunks; touching context merges.
    a = b''.join(f'{i}\n'.encode() for i in range(40))
    p = compare(a, a.replace(b'2\n', b'two\n'), ['-U1'])
    check(p.stdout.count(b'@@ -') == 4, p.stdout)
    old.write_bytes(b'old\n')
    new.write_bytes(b'new\n')
    p = run(['-', str(new)], input=b'old\n')
    check(p.returncode == 1 and b'-old\n+new\n' in p.stdout, p)
    p = run(['-q', str(old), str(new)])
    check(p.returncode == 1 and p.stdout.startswith(b'Files '), p)
    p = run(['--help'])
    check(p.returncode == 0 and b'Exit: 0' in p.stdout, p)
    p = run(['--unified=0', '--label', 'OLD', '--label', 'NEW', str(old), str(new)])
    check(p.returncode == 1 and p.stdout.startswith(b'--- OLD\t\n+++ NEW\t\n'), p)
    dash = root / '-name'
    dash.write_bytes(b'old\n')
    p = run(['--', '-name', 'new file'], cwd=root)
    check(p.returncode == 1, p)
    for args in [[], ['-r'], ['--patch'], ['-w'], ['--max-distance'], ['-U'],
                 ['-U', '-1'], ['--unified='], ['--minimal', '--patience'], ['--patience', '--histogram'], ['--max-distance', '4097'],
                 ['-U', '9999999999999999999999'], ['-', '-'],
                 [str(old), str(new), str(old)], [str(old), str(root / 'missing')],
                 [str(root), str(new)],
                 ['--label', 'bad\nlabel', str(old), str(new)],
                 ['--label', ''], ['--label', 'a', '--label', 'b', '--label', 'c']]:
        p = run(args)
        check(p.returncode == 2 and p.stderr.startswith(b'spark-diff:'), (args, p))
        check(not p.stdout, (args, p.stdout))
    for name in ['"quote', 'back\\slash', 'white space', 'ümlaut']:
        target = root / name
        old.write_bytes(b'old\n')
        new.write_bytes(b'new\n')
        p = run(['--label', 'a/' + name, '--label', 'b/' + name, str(old), str(new)])
        for command in (['patch', '--batch', '--fuzz=0', '-p1'],
                        ['git', 'apply', '--no-index', '-']):
            target.write_bytes(b'old\n')
            q = subprocess.run(command, input=p.stdout, cwd=root, capture_output=True)
            check(q.returncode == 0 and target.read_bytes() == b'new\n', (name, p.stdout, q))
    def all_lines(a, b, summary):
        old.write_bytes(a)
        new.write_bytes(b)
        p = run(['--all-lines', old, new])
        check(p.returncode == int(a != b) and p.stdout == summary and not p.stderr, p)

    all_lines(b'', b'x\n', b'distance 1\n')
    all_lines(b'a\n', b'', b'distance 1\nline 1 deleted after 0\n')
    all_lines(b'x\n', b'x\n', b'distance 0\nline 1 forced keep 1\n')
    all_lines(b'a\nb\n', b'a\na\nb\na\nb\n',
              b'distance 3\nline 1 ambiguous keep 1-2 4\nline 2 ambiguous keep 3 5\n')
    all_lines(b'a\na\na\n', b'a\n',
              b'distance 2\nline 1 optional keep 1 delete after 0\n'
              b'line 2 optional keep 1 delete after 0-1\nline 3 optional keep 1 delete after 1\n')
    all_lines(b'x\n', b'a\nb\n', b'distance 3\nline 1 deleted after 0-2\n')
    for args in (['--line', '1'], ['--witness', '1'], ['--minimal'], ['-q']):
        p = run(['--all-lines', *args, old, new])
        check(p.returncode == 2 and p.stderr and not p.stdout, p)
    if 'checks' not in Path(BIN).parts:
        # The full grid exceeds the allocation cap. A single extra copy
        # permits either adjacent match, including at the two ends.
        repeated = b'x\n' * 32768
        all_lines(repeated, repeated + b'x\n', b'distance 1\n' + b''.join(
            f'line {i} ambiguous keep {i}-{i+1}\n'.encode() for i in range(1, 32769)))
        # Equal lengths allow the probe, but four edits exceed its
        # two-edit budget. The packed fallback must retain every gap.
        prefix = b'x\n' * 22
        all_lines(prefix + b'a\nb\n', prefix + b'c\nd\n',
                  b'distance 4\n' + b''.join(
                      f'line {i} forced keep {i}\n'.encode() for i in range(1, 23))
                  + b'line 23 deleted after 22-24\nline 24 deleted after 22-24\n')
        old.write_bytes(b'x\n' * 32768)
        new.write_bytes(b'y\n' * 32768)
        p = run(['--all-lines', old, new])
        check(p.returncode == 2 and b'256 MiB' in p.stderr and not p.stdout, p)

    # A single traceback cannot distinguish these outcomes. Check both
    # the report and the position selected by each replayable patch.
    def query(a, b, line, summary):
        old.write_bytes(a)
        new.write_bytes(b)
        p = run(['--line', str(line), old, new])
        check(p.returncode == int(a != b) and p.stdout == summary and not p.stderr, p)

    query(b'a\n', b'a\nb\na\n', 1, b'ambiguous distance 2\nkeep 1\nkeep 3\n')
    for args in (['--line', '1', '--witness', '0'], ['--line', '1', '--witness', '2'],
                 ['--line', '0'], ['--line', '2'], ['--witness', '1'],
                 ['--line', '1', '--patience'], ['--line', '1', '-q']):
        p = run([*args, old, new])
        check(p.returncode == 2 and p.stderr and not p.stdout, p)
    for pos, hunk in [('1', b'@@ -1,0 +2,2 @@'), ('3', b'@@ -0,0 +1,2 @@')]:
        p = compare(b'a\n', b'a\nb\na\n', ['--line', '1', '--witness', pos, '-U0'])
        check(hunk in p.stdout, p)
    query(b'a\na\n', b'a\n', 1, b'optional distance 1\ndelete after 0\nkeep 1\n')
    for pos, hunk in [('0', b'@@ -1,1 +0,0 @@'), ('1', b'@@ -2,1 +1,0 @@')]:
        p = compare(b'a\na\n', b'a\n', ['--line', '1', '--witness', pos, '-U0'])
        check(hunk in p.stdout, p)
    query(b'a\n', b'a', 1, b'deleted distance 2\ndelete after 0\ndelete after 1\n')
    query(b'a\n', b'', 1, b'deleted distance 1\ndelete after 0\n')
    query(b'a\na\n', b'a\na\n', 2, b'forced distance 0\nkeep 2\n')
    compare(b'a\nx\nb\n', b'z\na\nx\nb\nc\n', ['--line', '2', '--witness', '3'])

    old.write_bytes(b'a\0b')
    p = run([str(old), str(new)])
    check(p.returncode == 2 and b'NUL' in p.stderr and not p.stdout, p)
checks.passed('CLI checks (GNU patch and git apply roundtrips)')
