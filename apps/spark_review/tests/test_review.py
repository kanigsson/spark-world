#!/usr/bin/env python3
"""Repository fixtures, ANSI composition, independent patch replay and a real PTY."""
import fcntl
import os
from pathlib import Path
import pty
import random
import re
import resource
import select
import signal
import struct
import subprocess
import sys
import tempfile
import termios
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / 'tools'))
import clitest
from terminal_screen import Screen

ROOT = Path(__file__).resolve().parents[1]
BIN = clitest.binary('REVIEW_BIN', ROOT / 'bin/spark-review')
checks = clitest.Checks()
SGR = re.compile(rb'\x1b\[[0-9;]*(?:m|K)')
ENV = dict(os.environ, TERM='xterm-256color', GIT_CONFIG_NOSYSTEM='1')
ENV.pop('NO_COLOR', None)


def run(args=(), cwd=None, env=None, code=0):
    p = subprocess.run([BIN, '--no-pager', *map(str, args)], cwd=cwd,
                       env=env or ENV, capture_output=True, timeout=45)
    checks.ok(p.returncode == code, (args, p.returncode, p.stdout[:500], p.stderr))
    return p.stdout


def git(repo, *args):
    return subprocess.check_output(['git', '-C', str(repo), *args], stderr=subprocess.DEVNULL)


def source_color(output, text):
    """Interpret foreground SGR state rather than match a particular run split."""
    last = b''
    plain = bytearray()
    colors = []
    pos = 0
    for m in SGR.finditer(output):
        plain.extend(output[pos:m.start()])
        colors.extend([last] * (m.start() - pos))
        if m.group().startswith(b'\x1b[38;2;'):
            last = m.group()
        pos = m.end()
    plain.extend(output[pos:])
    colors.extend([last] * (len(output) - pos))
    at = bytes(plain).index(text)
    return colors[at:at + len(text)]


def file_tests(tmp):
    a, b = tmp / 'old.adb', tmp / 'new.adb'
    a.write_bytes(b'procedure P is\nbegin\n   X := 1;\nend P;\n')
    b.write_bytes(b'procedure P is\nbegin\n   X := 2; -- note\nend P;\n')
    args = ['--no-index', a.name, b.name]
    plain = run(['--color=never', *args], tmp)
    color = run(['--color=always', *args], tmp)
    checks.ok(SGR.sub(b'', color) == plain, 'styling preserves every displayed byte')
    checks.ok(b'\x1b[48;2;230;255;236m' in color and b'\x1b[48;2;255;235;233m' in color, 'default light diff backgrounds')
    checks.ok(source_color(color, b'procedure') == [b'\x1b[38;2;110;40;150m'] * 9, 'Ada keyword foreground')
    dark = run(['--theme=dark', '--color=always', *args], tmp)
    checks.ok(b'\x1b[48;2;74;38;40m' in dark and b'\x1b[48;2;35;65;42m' in dark, 'explicit dark backgrounds')
    checks.ok(source_color(dark, b'procedure')[0] == b'\x1b[38;2;204;153;255m', 'coordinated dark syntax palette')
    run(['--exit-code', *args], tmp, code=1)
    checks.ok(run(['--no-index', a.name, a.name], tmp) == b'', 'identical files are silent')

    # Runtime roundtrip with an independent patch consumer, on source for which
    # the viewer's visible escaping leaves the actual text unchanged.
    rng = random.Random(71)
    for i in range(35):
        old = [rng.choice([b'a\n', b'b\n', b'rare\n', b'\n']) for _ in range(rng.randrange(35))]
        new = list(old)
        for _ in range(6):
            pos = rng.randrange(len(new) + 1)
            new[pos:pos + rng.randrange(3)] = [rng.choice([b'x\n', b'a\n', b'\n'])]
        a.write_bytes(b''.join(old)); b.write_bytes(b''.join(new))
        method = ('histogram', 'patience', 'myers')[i % 3]
        output = run(['--diff=' + method, '-U' + str(i % 5), *args], tmp)
        patch = tmp / 'change.patch'; patch.write_bytes(output)
        applied = tmp / 'applied'
        p = subprocess.run(['patch', '--batch', '--fuzz=0', '-o', applied, a, patch],
                           capture_output=True, timeout=10)
        checks.ok(p.returncode == 0 and applied.read_bytes() == b.read_bytes(), (p.stdout, p.stderr, output))

    repeated = b'common\n' * 4
    a.write_bytes(repeated + b'moved\n')
    b.write_bytes(b'moved\n' + repeated)
    patience = run(['--diff=patience', '-U0', *args], tmp)
    myers = run(['--diff=myers', '-U0', *args], tmp)
    checks.ok(b'+common\n' in patience and b'+moved\n' in myers,
              'Patience keeps the unique anchor and Myers keeps the repeated block')

    a.write_bytes(b'old\x1b[31m\r\nlast'); b.write_bytes(b'new\x1b]52;bad\r\nlast\n')
    plain = run(args, tmp)
    checks.ok(b'\x1b' not in plain and b'\\x1b[31m' in plain and b'\\x0d' in plain, 'visible source controls')
    checks.ok(b'\\ No newline at end of file' in plain, 'missing final newline marker')
    color = run(['--color=always', *args], tmp)
    checks.ok(SGR.sub(b'', color) == plain, 'source cannot inject an extra ANSI sequence')
    a.write_bytes(b'a\0b'); b.write_bytes(b'a\0c')
    checks.ok(b'Binary file change' in run(args, tmp), 'binary file comparison')

    # State comes from the complete file, including lines excluded by -U0.
    for suffix, opening, closing, token, fg in [
        ('py', b'"""\n', b'"""\n', b'class', b'\x1b[38;2;195;225;150m'),
        ('ml', b'(* outer\n(* nested *)\n', b'*)\n', b'let', b'\x1b[38;2;145;155;165m'),
    ]:
        x, y = tmp / ('old.' + suffix), tmp / ('new.' + suffix)
        x.write_bytes(opening + b'unchanged\n' * 8 + token + b' old\n' + closing)
        y.write_bytes(opening + b'unchanged\n' * 8 + token + b' new\n' + closing)
        out = run(['--theme=dark', '--color=always', '-U0', '--no-index', x.name, y.name], tmp)
        checks.ok(source_color(out, token + b' old')[0] == fg, ('full-file state', suffix))
        checks.ok(source_color(out, token + b' new')[0] == fg, ('independent new state', suffix))
    x, y = tmp / 'old.py', tmp / 'new.py'
    x.write_bytes(b'"""\ndef old\n"""\n'); y.write_bytes(b'pass\ndef new\npass\n')
    out = run(['--theme=dark', '--color=always', '--no-index', x.name, y.name], tmp)
    checks.ok(source_color(out, b'def old')[0] == b'\x1b[38;2;195;225;150m', 'old revision string state')
    checks.ok(source_color(out, b'def new')[0] == b'\x1b[38;2;204;153;255m', 'new revision keyword state')
    for args_bad in [['-U-1'], ['--context', '10001'], ['--color=bad'], ['--no-index', a], ['--pager=always'], ['--bad']]:
        run(args_bad, tmp, code=2)
    run(['--diff=unknown', *args], tmp, code=2)
    checks.ok(run(['--help'], tmp).startswith(b'Usage:'), 'help outside Git')
    huge = tmp / 'too-large.adb'
    with huge.open('wb') as f: f.truncate(8 * 1024 * 1024 + 1)
    run(['--no-index', a, huge], tmp, code=2)



def repository_tests(tmp):
    repo = tmp / 'repo'; repo.mkdir()
    git(repo, 'init', '-q', '-b', 'main')
    git(repo, 'config', 'user.email', 'test@example.invalid'); git(repo, 'config', 'user.name', 'Fixture')
    (repo / 'p.adb').write_bytes(b'procedure P is\nbegin\n   null;\nend P;\n')
    git(repo, 'add', 'p.adb')
    out = run(['--repo', repo, '--staged'])
    checks.ok(b'+++ b/p.adb' in out and b'+procedure P is' in out, 'staged unborn HEAD')
    git(repo, 'commit', '-qm', 'base')
    base = git(repo, 'rev-parse', 'HEAD').strip().decode()
    (repo / 'p.adb').write_bytes(b'procedure P is\nbegin\n   X := 1;\nend P;\n')
    git(repo, 'add', 'p.adb'); git(repo, 'commit', '-qm', 'one')
    tip = git(repo, 'rev-parse', 'HEAD').strip().decode()
    (repo / 'p.adb').write_bytes(b'procedure P is\nbegin\n   X := 2;\nend P;\n')
    (repo / 'untracked.py').write_bytes(b'def hidden(): pass\n')
    before = git(repo, 'status', '--porcelain=v1', '-z')
    index_before = (repo / '.git/index').read_bytes()
    out = run(['--repo', repo])
    checks.ok(b'-   X := 1;' in out and b'+   X := 2;' in out and b'untracked.py' not in out, 'index vs tracked worktree')
    out = run(['--repo', repo, base, tip])
    checks.ok(b'-   null;' in out and b'+   X := 1;' in out, 'tree vs tree')
    out = run(['--repo', repo, base])
    checks.ok(b'-   null;' in out and b'+   X := 2;' in out, 'tree vs worktree')
    checks.ok(run(['--repo', repo, '--staged']) == b'', 'clean index')
    checks.ok(run(['--repo', repo, '--', 'missing']) == b'', 'path selection')
    checks.ok(git(repo, 'status', '--porcelain=v1', '-z') == before and (repo / '.git/index').read_bytes() == index_before, 'read-only repository and index')
    git(repo, 'add', 'p.adb')
    checks.ok(b'+   X := 2;' in run(['--repo', repo, '--staged']), 'staged comparison')
    os.chmod(repo / 'p.adb', 0o755)
    checks.ok(b'100755' in run(['--repo', repo]), 'mode-only change')
    git(repo, 'add', 'p.adb'); git(repo, 'commit', '-qm', 'mode')
    git(repo, 'mv', 'p.adb', 'renamed.adb')
    checks.ok(b'RENAMED' in run(['--repo', repo, '--staged']), 'rename metadata')
    git(repo, 'commit', '-qm', 'rename')
    os.unlink(repo / 'renamed.adb')
    checks.ok(b'--- a/renamed.adb' in run(['--repo', repo]), 'file deletion')
    (repo / 'renamed.adb').write_bytes(b'procedure P is\nbegin\n   null;\nend P;\n')
    git(repo, 'add', 'renamed.adb'); git(repo, 'commit', '-qm', 'restore')
    # The first rare target line moved across a longer unchanged block.
    (repo / 'reordered.txt').write_bytes(b'a\nb\nc\nd\nmoved\n')
    git(repo, 'add', 'reordered.txt')
    (repo / 'reordered.txt').write_bytes(b'moved\na\nb\nc\nd\n')
    args = ['-U0', '--', 'reordered.txt']
    histogram = run(['--diff=histogram', *args], repo)
    checks.ok(run(args, repo) == histogram, 'histogram is the default')
    for method in ('histogram', 'patience', 'myers'):
        out = run(['--diff=' + method, *args], repo)
        edits = [line for line in out.splitlines()
                 if line.startswith((b'+', b'-')) and not line.startswith((b'+++ ', b'--- '))]
        checks.ok(edits == [b'+moved', b'-moved'], (method, edits))
    # Multiple files and hunks for pager navigation.
    for name in ('one.py', 'two.ml'):
        (repo / name).write_text(''.join(f'line_{i:02d}\n' for i in range(70)))
    git(repo, 'add', '.'); git(repo, 'commit', '-qm', 'pager base')
    for name in ('one.py', 'two.ml'):
        lines = (repo / name).read_text().splitlines(True)
        lines[5] = 'needle first\n'; lines[50] = 'needle second\n'
        (repo / name).write_text(''.join(lines))
    (repo / 'unicode.py').write_text('print("一a")\n')
    git(repo, 'add', 'unicode.py'); git(repo, 'commit', '-qm', 'wide glyph')
    (repo / 'unicode.py').write_text('print("一b")\n')
    return repo


def commit_tests(tmp):
    repo = tmp / 'history'
    git(tmp, 'init', '-qb', 'main', str(repo))
    git(repo, 'config', 'user.email', 'test@example.invalid')
    git(repo, 'config', 'user.name', 'Fixture')
    run(['--commit'], repo, code=2)
    (repo / 'main.txt').write_text('root\n')
    git(repo, 'add', 'main.txt')
    initial = run(['--staged'], repo)
    git(repo, 'commit', '-qm', 'root')
    checks.ok(b'+root\n' in initial and run(['--commit'], repo) == b'root\n\n' + initial,
              'root commit shows its message and initial files')

    (repo / 'main.txt').write_text('first change\n')
    git(repo, 'commit', '-qam', 'Update main', '-m', 'Why café?\n  Keep \x1b[31m literal.')
    git(repo, 'tag', '-a', 'first', '-m', 'annotated tag')
    git(repo, 'switch', '-qc', 'side')
    (repo / 'side.txt').write_text('from side\n')
    git(repo, 'add', 'side.txt')
    git(repo, 'commit', '-qm', 'side change')
    git(repo, 'switch', '-q', 'main')
    (repo / 'main.txt').write_text('later change\n')
    git(repo, 'commit', '-qam', 'later change')
    git(repo, 'merge', '-q', '--no-ff', '-m', 'merge side', 'side')
    (repo / 'main.txt').write_text('staged\n')
    git(repo, 'add', 'main.txt')
    (repo / 'main.txt').write_text('unstaged\n')

    first = run(['HEAD~3', 'HEAD~2'], repo)
    message = 'Update main\n\nWhy café?\n  Keep \\x1b[31m literal.\n\n'.encode()
    checks.ok(first.startswith(b'diff --git ') and b'+first change\n' in first
              and run(['--commit', 'HEAD~2'], repo) == message + first,
              'only commit mode includes the selected message, with escaped controls')
    checks.ok(run(['--commit', 'first', '--', 'main.txt'], repo) == message + first,
              'annotated tag and path filter')
    colored = run(['--commit', 'first', '--color=always'], repo)
    checks.ok(SGR.sub(b'', colored) == message + first, 'ANSI preserves message text')
    s = Session(repo, '--commit', 'first')
    try:
        s.wait(b'Update main')
        s.key(b'/Why\r', b'match at line 3')
        s.key(b'}', b'+first change')
        s.close()
    finally:
        if s.p.poll() is None: s.p.kill(); s.p.wait()
    merge = run(['--commit', '--exit-code'], repo, code=1)
    checks.ok(b'+from side\n' in merge and merge == b'merge side\n\n' + run(['HEAD^1', 'HEAD'], repo),
              'default HEAD compares a merge against its first parent')
    checks.ok(run(['--commit', '--exit-code', '--', 'main.txt'], repo) == b'',
              'filtered merge with no changes')
    for args in (['missing'], ['HEAD^{tree}'], ['HEAD', 'HEAD'], ['--staged'],
                 ['--no-index', 'main.txt', 'side.txt']):
        run(['--commit', *args], repo, code=2)
    git(repo, 'commit', '--only', '--allow-empty', '-qm', 'Empty commit')
    checks.ok(run(['--commit', '--exit-code'], repo) == b'Empty commit\n\n',
              'a message alone is not a change')
    git(repo, 'commit', '--allow-empty-message', '-qm', '')
    checks.ok(run(['--commit', '--exit-code'], repo, code=1) == run(['HEAD^', 'HEAD'], repo),
              'empty message adds no blank rows')


def merge_tests(tmp):
    repo = tmp / 'merges'
    git(tmp, 'init', '-qb', 'main', str(repo))
    git(repo, 'config', 'user.email', 'test@example.invalid')
    git(repo, 'config', 'user.name', 'Fixture')
    # Two independent regions. The four possible clean byte strings
    # are known without relying on the analyzer's enumeration order.
    base, left, right = b'a\na\n#\nb\nb\n', b'a\n#\nb\n', b'a\nx\na\n#\nb\ny\nb\n'
    choices = {a + b'#\n' + b for a in (b'a\nx\n', b'x\na\n')
               for b in (b'b\ny\n', b'y\nb\n')}
    files = {
        'a.adb': (base, left, right, b'a\nx\n#\nb\ny\n'),
        'b.adb': (base, left, right, b'x\na\n#\nb\ny\n'),
        'kept.adb': (base, left, right, left),
        'manual.txt': (base, left, right, b'hand edited\n'),
        'conditional.txt': (b'a\n', b'a\na\n', b'a\nb\n', b'a\na\nb\n'),
        'conflict.txt': (b'old\n', b'left\n', b'right\n', b'both\n'),
        'simple.txt': (b'A\nB\n', b'L\nB\n', b'A\nR\n', b'L\nR\n'),
        'binary': (b'\x00old', b'\x00left', b'\x00right', b'\x00both'),
        'odd\x1b.py': (b'z\nz\n', b'z\n', b'z\n\x1b[31m\nz\n', b'z\n\x1b[31m\n'),
    }

    def commit(i, *parents):
        for name, values in files.items():
            (repo / name).write_bytes(values[i])
        git(repo, 'add', '.')
        tree = git(repo, 'write-tree').strip().decode()
        return git(repo, 'commit-tree', tree, '-m', 'Merge fixture',
                   *[arg for p in parents for arg in ('-p', p)]).strip().decode()

    root = commit(0)
    l, r = commit(1, root), commit(2, root)
    merged = commit(3, l, r)
    octopus = commit(3, l, r, root)
    unrelated = commit(1)
    disjoint = commit(3, l, unrelated)
    git(repo, 'update-ref', 'refs/heads/main', merged)
    git(repo, 'tag', '-a', 'selected', '-m', 'annotated')
    (repo / 'a.adb').write_bytes(b'staged\n')
    git(repo, 'add', 'a.adb')
    (repo / 'a.adb').write_bytes(b'unstaged\n')
    before = (repo / '.git/index').read_bytes()
    ordinary = run(['--commit'], repo)
    checks.ok(b'AMBIGUOUS MERGE' not in ordinary and b'kept.adb' not in ordinary)
    out = run(['--merge', '--exit-code'], repo, code=1)
    checks.ok(out.startswith(b'Merge fixture\n\n') and out.count(b'AMBIGUOUS MERGE') == 5, out)
    checks.ok(b'one clean result, conflict also possible  recorded is clean' in out)
    checks.ok(b'inevitable conflict' in out and b'Binary file change' in out)
    checks.ok(b'\x1b' not in out and b'odd\\x1b.py' in out and b'\\x1b[31m' in out)
    checks.ok(SGR.sub(b'', run(['--merge', 'selected', '--color=always'], repo)) == out)
    checks.ok(run(['--merge', '--', 'simple.txt'], repo) ==
              run(['--commit', '--', 'simple.txt'], repo))
    checks.ok(run(['--merge', '--', 'missing'], repo) == b'')
    checks.ok(run(['--merge', '--', 'binary'], repo) == run(['--commit', '--', 'binary'], repo))
    checks.ok(b'unchanged from first parent' in run(['--merge', '--', 'kept.adb'], repo))
    checks.ok(b'recorded outside line policy' in run(['--merge', '--', 'manual.txt'], repo))
    for name in ('a.adb', 'b.adb'):
        view = run(['--merge', 'selected', '-U10', '--', name], repo)
        header, block = view.split(b'AMBIGUOUS MERGE  ' + name.encode() + b'\n')
        checks.ok(b'diff --git' in header and b'2 regions' in block)
        # Recover the two full alternatives from the context-rich hunk.
        rows = block.split(b'@@\n', 1)[1].splitlines(keepends=True)
        old, new = [b''.join(line[1:] for line in rows if line[:1] in kinds)
                    for kinds in (b' -', b' +')]
        checks.ok({old, new} <= choices and all(x != y for x, y in
                  zip(old.split(b'#\n'), new.split(b'#\n'))), (old, new))
        if name == 'a.adb':
            checks.ok(old == files[name][3] and b'--- recorded\n+++ clean alternative' in block)
        else:
            checks.ok(files[name][3] not in (old, new) and b'recorded is another clean result' in block
                      and b'--- clean example 1\n+++ clean example 2' in block)
    limited = run(['--merge', '--merge-limit', '1', '--', 'a.adb'], repo)
    checks.ok(b'unresolved' in limited and b'AMBIGUOUS' not in limited and b'@@' in limited)
    for args in (['--merge', root], ['--merge', l], ['--merge', octopus], ['--merge', disjoint],
                 ['--merge', '--commit'], ['--merge', '--staged'], ['--merge', l, r],
                 ['--merge-limit', '1'], ['--merge', '--merge-limit', '0'],
                 ['--merge', '--merge-limit', '1_000']):
        checks.ok(not run(args, repo, code=2))
    checks.ok((repo / '.git/index').read_bytes() == before
              and (repo / 'a.adb').read_bytes() == b'unstaged\n')
    s = Session(repo, '--merge', '--', 'a.adb', 'b.adb')
    try:
        s.wait(b'a/A alternatives 2')
        s.key(b'a', b'AMBIGUOUS MERGE  a.adb')
        s.key(b'a', b'AMBIGUOUS MERGE  b.adb')
        s.key(b'A', b'AMBIGUOUS MERGE  a.adb')
        s.close()
    finally:
        if s.p.poll() is None: s.p.kill(); s.p.wait()


def assembly_tests(tmp):
    repo = tmp / 'assembly'
    git(tmp, 'init', '-qb', 'main', str(repo))
    git(repo, 'config', 'user.email', 'test@example.invalid')
    git(repo, 'config', 'user.name', 'Fixture')
    git(repo, 'config', 'core.filemode', 'true')
    (repo / 'a').write_bytes(b'alpha\nbeta\ngamma\nomega')
    (repo / 'b').write_bytes(b'no\0')
    (repo / 'c').write_bytes(b'contents\n')
    git(repo, 'add', '.')
    git(repo, 'commit', '-qm', 'base')
    (repo / 'a').write_bytes(b'alpha 2\nbeta\ngamma\nomega 2')
    (repo / 'b').write_bytes(b'yes\0')
    (repo / 'c').chmod(0o755)
    git(repo, 'commit', '-qam', 'Test assembly', '-m', 'body\n\nmore')
    expected = br"""Test assembly

body

more

diff --git a/a b/a
MODIFIED  old mode 100644  new mode 100644
--- a/a
+++ b/a
@@ -1,1 +1,1 @@
-alpha
+alpha 2
@@ -4,1 +4,1 @@
-omega
\ No newline at end of file
+omega 2
\ No newline at end of file
diff --git a/b b/b
MODIFIED  old mode 100644  new mode 100644
Binary file change
diff --git a/c b/c
MODIFIED  old mode 100644  new mode 100755
"""
    args = ['--commit', '-U0']
    checks.ok(run(args, repo) == expected, 'complete message, hunks and file order')
    checks.ok(SGR.sub(b'', run([*args, '--color=always'], repo)) == expected,
              'coloured output follows the same document')


class Session:
    def __init__(self, repo, *args, stack_limit=None):
        self.master, self.slave = pty.openpty()
        fcntl.ioctl(self.slave, termios.TIOCSWINSZ, struct.pack('HHHH', 10, 65, 0, 0))
        self.saved = termios.tcgetattr(self.slave)
        def limit_stack():
            if stack_limit: resource.setrlimit(resource.RLIMIT_STACK, (stack_limit, stack_limit))
        self.p = subprocess.Popen([BIN, '--repo', str(repo), '--pager=always', *args],
                                  stdin=self.slave, stdout=self.slave, stderr=self.slave,
                                  env=ENV, start_new_session=True, preexec_fn=limit_stack)
        self.data = b''
        self.screen = Screen(10, 65)

    def wait(self, text, seconds=8):
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            if b'\x1b[?2026l' in self.data and (text in self.screen.text().encode() or text in self.data):
                checks.counted(); return
            ready, _, _ = select.select([self.master], [], [], .05)
            if ready:
                chunk = os.read(self.master, 65536)
                self.data += chunk
                self.screen.feed(chunk)
            if self.p.poll() is not None and not ready: break
        raise AssertionError((text, self.data[-3000:], self.p.poll()))

    def key(self, data, expect):
        self.data = b''
        os.write(self.master, data)
        self.wait(expect)

    def close(self, sig=False, key=b'q'):
        if sig: self.p.send_signal(signal.SIGTERM)
        else: os.write(self.master, key)
        self.p.wait(timeout=8)
        while select.select([self.master], [], [], .03)[0]:
            self.data += os.read(self.master, 65536)
        checks.ok(self.p.returncode == 0, self.data[-1000:])
        checks.ok(b'\x1b[?1049l' in self.data, 'alternate screen restored')
        checks.ok(termios.tcgetattr(self.slave) == self.saved, 'terminal attributes restored')
        os.close(self.master); os.close(self.slave)


def pager_tests(repo):
    matches = [i for i, line in enumerate(run(['--repo', repo]).splitlines(), 1)
               if b'needle' in line]
    checks.ok(len(matches) == 4, 'independent search result rows')
    s = Session(repo)
    try:
        s.wait(b'q quit')
        checks.ok(b'\x1b[?1049h' in s.data, 'native pager entered alternate screen')
        s.key(b'j', b'2/')
        s.key(b'/needle\r', f'match at line {matches[0]}'.encode())
        s.key(b'n', f'match at line {matches[1]}'.encode())
        s.key(b'N', f'match at line {matches[0]}'.encode())
        s.key(b'/abandon', b'/abandon')
        s.key(b'\x1b', b'q quit')
        s.key(b'n', f'match at line {matches[1]}'.encode())
        s.key(b'g', b'1/')
        s.key(b']', b'q quit')
        s.key(b'}', b'q quit')
        s.key(b'}', '一'.encode())
        checks.ok('一' in s.screen.text(), 'wide glyph survives continuation cells')
        s.key(b'/' + '一'.encode(), '/一'.encode())
        s.key(b'\r', b'match at line')
        s.screen.resize(6, 32)
        fcntl.ioctl(s.slave, termios.TIOCSWINSZ, struct.pack('HHHH', 6, 32, 0, 0))
        s.p.send_signal(signal.SIGWINCH)
        s.key(b'g', b'spark-review')
        s.close()
    finally:
        if s.p.poll() is None: s.p.kill(); s.p.wait()
    s = Session(repo, '--color=never')
    s.wait(b'q quit')
    s.close(sig=True)
    s = Session(repo)
    s.wait(b'q quit')
    s.key(b'/', b'/')
    s.close(key=b'\x03')


def large_inputs(tmp):
    a, b = tmp / 'large-old.py', tmp / 'large-new.py'
    size = 8 * 1024 * 1024
    a.write_bytes(b'a' * (size - 1) + b'\n')
    b.write_bytes(b'b' * (size - 1) + b'\n')
    def limit_stack(): resource.setrlimit(resource.RLIMIT_STACK, (2 * 1024 * 1024, 2 * 1024 * 1024))
    p = subprocess.run([BIN, '--no-pager', '--color=never', '--no-index', a, b],
                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, env=ENV,
                       preexec_fn=limit_stack, timeout=45)
    checks.ok(p.returncode == 0, ('large plain diff with 2 MiB stack', p.stderr))
    s = Session(tmp, '--no-index', str(a), str(b), stack_limit=2 * 1024 * 1024)
    try:
        s.wait(b'q quit', seconds=45)
        s.close()
    finally:
        if s.p.poll() is None: s.p.kill(); s.p.wait()


with tempfile.TemporaryDirectory(prefix='spark-review-test-') as directory:
    tmp = Path(directory)
    file_tests(tmp)
    repo = repository_tests(tmp)
    commit_tests(tmp)
    merge_tests(tmp)
    assembly_tests(tmp)
    pager_tests(repo)
    large_inputs(tmp)
checks.passed('diff viewer checks (patch replay, Git fixtures, ANSI and PTY)')
