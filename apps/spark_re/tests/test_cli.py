"""Deterministic differential tests: independent Python re and GNU grep -E."""
import itertools
import os
from pathlib import Path
import random
import re
import subprocess
import tempfile

import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tools"))
import clitest

BIN = clitest.binary('SPARK_GREP', 'bin/spark-grep')
ENV = dict(os.environ, LC_ALL='C')
checks = clitest.Checks()

def run(args, data=b'', binary=BIN):
    return subprocess.run([binary, *args], input=data, capture_output=True,
                          env=ENV, timeout=15)

def check(args, data, output, status):
    p = run(args, data)
    assert (p.returncode, p.stdout) == (status, output), (args, p, output, status)
    checks.counted()

texts = [''.join(x) for n in range(6) for x in itertools.product('ab', repeat=n)]
texts += ['c', 'abc', 'xyz', '123', ']-', 'a.b', 'A', '\r']
data = ('\n'.join(texts) + '\n').encode()
patterns = ['', 'a', '.', '^$', '^a', 'a$', 'a|b', '(ab|a)*b', '(a*)*',
            '(a?)*', '((a|)*)*b', '()', '|', 'a|', '|a', 'a||b',
            '[a-b]+', '[^a-b]*', '[]-]+', '[-ab]', '[a-]', '\\.',
            'a{0}', 'a{2}', 'a{0,3}', 'a{2,}', '(ab|a){1,3}', 'a^', '$a',
            '(^|a)*b$', '(^$)*', '(a|$)*', 'a($|b)*', '($a|^b)*',
            '($a|^b)+', '(a?|b?)*c', '((^|$)|())*a', '(|a)',
            '((a?|^)|($|b?))*', '((a?|^)|($|b?))*a$',
            '[ab]|[cd]', 'a|[xy]', '([ab]|[0-9])ab', '[ab]|[^ab]']
rng = random.Random(20260911)
def expression(depth):
    if depth == 0:
        return rng.choice(['a', 'b', '.', '[ab]', '[^a]', '()'])
    x = expression(depth - 1)
    return rng.choice([f'({x})*', f'({x})+', f'({x})?', f'({x}){{0,2}}',
                       f'({x}|{expression(depth - 1)})', x + expression(depth - 1)])
patterns += [expression(3) for _ in range(250)]
for pattern in patterns:
    for whole in [False, True]:
        flags = ['-x'] if whole else []
        predicate = re.compile(pattern).fullmatch if whole else re.compile(pattern).search
        expected = ''.join(t + '\n' for t in texts if predicate(t) is not None).encode()
        check([*flags, '-e', pattern], data, expected, 0 if expected else 1)
        reference = run(['-aE', *flags, '-e', pattern], data, 'grep')
        assert (reference.returncode, reference.stdout) == (0 if expected else 1, expected), pattern
        checks.counted()

# Python supports lazy quantifiers. GNU grep -E interprets a second
# quantifier differently, so use Python alone for this set.
lazy_patterns = [
    atom + quantifier + suffix
    for atom, quantifier, suffix in itertools.product(
        ['a', '.', '(a|aa)', '(b?)'],
        ['*?', '+?', '??', '{1}?', '{1,2}?', '{2,}?'],
        ['a$', 'b$', '[b]$', 'ab'])
]
# Nullable prefixes and nested alternatives can admit a match even
# when the first choice at the next byte fails.
lazy_patterns += [
    f'{before}({choices}){after}'
    for before, choices, after in itertools.product(
        ['.*?', '^a*?', '(ab){0,2}?'],
        ['ab|ba', '[ac]|[bd]', 'b|ab|a|ca', 'ab|ba|^|$', '|a|b|c|d|e'],
        ['', '$', 'a$'])
]
# A leading optional repeat can be omitted in search mode.
# Whole matching must account for every byte of the prefix.
lazy_patterns += [
    f'{body}{{0,2}}?{suffix}'
    for body, suffix in itertools.product(
        ['a', '[ab]', '(ab)', '(a|b)', '(a|bb)', '(a?)'],
        ['', '$', 'ab', '[ab]a', 'b$', 'a$b'])
]
# The anchored cases can move repetition bounds into a length check.
lazy_patterns += [
    f'^{prefix}{atom}{q}{suffix}$'
    for prefix, atom, q, suffix in itertools.product(
        ['', 'a'], ['a', '[ab]', '.'], ['{0,3}?', '{3}?', '{2,4}?'], ['', 'b'])
]
# Repeated words of fixed width, alternatives with a one-byte branch,
# and near misses that need the ordinary compiler.
lazy_patterns += [
    f'^{prefix}({body})*?{suffix}$'
    for prefix, body, suffix in itertools.product(
        ['', 'b'], ['aa', '[ab][ba]', 'a|aa', 'aa|a', 'aa|aaa', 'a|ab', 'a(a|aa)'],
        ['', 'a'])
]
# Search can stop at a delimiter excluded from every preceding byte
# test. Compare both modes when it can also occur in the prefix.
lazy_patterns += [
    f'^{prefix}{body}{suffix}'
    for prefix, body, suffix in itertools.product(
        ['', 'a', 'b'], ['a{1,2}?', '[^b]{0,3}?', '(aa)*?', '(a|aa)*?'],
        ['a', 'b'])
]
# Equal-length alternatives can share a loop and a length check.
# Alternatives of different lengths still need the ordinary compiler.
lazy_patterns += [
    f'^({body}){q}{suffix}'
    for body, q, suffix in itertools.product(
        ['ab', 'a[ab]', 'ab|ba', 'a|ab'], ['{0,2}?', '{2,3}?'],
        ['a$', 'b', '$'])
]
for pattern in lazy_patterns:
    compiled = re.compile(pattern)
    for flags, predicate in [([], compiled.search), (['-x'], compiled.fullmatch)]:
        expected = ''.join(t + '\n' for t in texts if predicate(t)).encode()
        check([*flags, '-e', pattern], data, expected, 0 if expected else 1)

# Both GNAT.Regpat regressions involve a known following literal. Strip
# that required suffix and check the prefix directly on every short input.
binary = [''.join(x) for n in range(7) for x in itertools.product('ab', repeat=n)]
records = ('\n'.join(binary) + '\n').encode()
bounds = [('{1}?', 1, 1), ('{1,2}?', 1, 2), ('{2,3}?', 2, 3),
          ('{0,2}?', 0, 2), ('{2,}?', 2, None),
          ('*?', 0, None), ('+?', 1, None), ('??', 0, 1)]
prefix_cases = 0
for atom, (quantifier, low, high), suffix in itertools.product(
        ['a', 'b', '.'], bounds, ['a', 'b', 'ba', 'bb']):
    pattern = f'^{atom}{quantifier}{suffix}$'
    selected = []
    for text in binary:
        prefix = text[:-len(suffix)]
        if (text.endswith(suffix) and len(prefix) >= low
                and (high is None or len(prefix) <= high)
                and (atom == '.' or prefix == atom * len(prefix))):
            selected.append(text + '\n')
    prefix_cases += 1
    for flags in ([], ['-x']):
        check([*flags, '-e', pattern], records, ''.join(selected).encode(), 0)

for pattern in ['(', ')', '[', '[z-a]', 'a{', 'a{256}', 'a{2,1}', '*',
                'a**', 'a+??', '\\1', '(?=a)', '[[:alpha:]]', '\\d', '\\', 'a}']:
    p = run(['-e', pattern], data)
    assert p.returncode == 2 and p.stderr and not p.stdout, (pattern, p)
    checks.counted()
for args in [['-P', 'a'], ['--unknown', 'a'], ['-i', 'a'], [], ['-e'], ['-e', 'a', '-e', 'b']]:
    p = run(args)
    assert p.returncode == 2 and p.stderr, (args, p)
    checks.counted()
check(['-nv', 'a'], b'a\nb\n\nlast', b'2:b\n3:\n', 0)
check(['-c', 'a'], b'a\nb\na', b'2\n', 0)
check(['-q', 'a'], b'a\nb', b'', 0)
check(['-q', 'x'], b'a\nb', b'', 1)
check(['-F', 'a.b'], b'axb\na.b', b'a.b\n', 0)
check(['-F', 'a*?a'], b'aa\na*?a\n', b'a*?a\n', 0)
check(['--', '-a'], b'-a\nb\n', b'-a\n', 0)
check(['-z', '^a.*b$'], b'a\nb\0abc\0', b'a\nb\0', 0)
check(['.', '-'], b'\0\r\n', b'\0\r\n', 0)
check([''], b'', b'', 1)
check([''], b'\n', b'\n', 0)
for size in [65535, 65536, 65537]:
    payload = b'a' * size + b'\0\0end'
    check(['-z', ''], payload, payload + b'\0', 0)
check(['a'], b'a' * 150000, b'a' * 150000 + b'\n', 0)
check(['(a|aa)*b'], b'a' * 10000 + b'\n', b'', 1)
with tempfile.TemporaryDirectory() as directory:
    a, b = (Path(directory) / x for x in ['a', 'b'])
    a.write_bytes(b'aa\nbb')
    b.write_bytes(b'ab\n')
    check(['-n', 'a', str(a), str(b)], b'', f'{a}:1:aa\n{b}:1:ab\n'.encode(), 0)
    check(['-hc', 'a', str(a), str(b)], b'', b'1\n1\n', 0)
    check(['-l', 'a', str(a), str(b)], b'', f'{a}\n{b}\n'.encode(), 0)
    p = run(['a', str(a) + '.missing', str(b)])
    assert p.returncode == 2 and p.stderr and p.stdout == f'{b}:ab\n'.encode()
    checks.counted()
checks.passed(f'differential and CLI checks ({len(patterns)} shared, '
              f'{len(lazy_patterns)} lazy, {prefix_cases} prefix cases)')
