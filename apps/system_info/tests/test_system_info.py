"""OS-source contracts, byte preservation and independent procfs parsing."""
from __future__ import annotations
import argparse
import os
import random
import selectors
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
import clitest
CHECKS = clitest.Checks()
BIN = ROOT / 'apps/system_info/bin'
DISPLAY = ROOT / 'apps/display/bin/ion-display'
DRIVER = ROOT / 'apps/system_info/obj/tests/records_driver'
PATH = os.pathsep.join(str(p) for p in [BIN, DISPLAY.parent, ROOT/'apps/ion_tools/bin']) + os.pathsep + os.defpath
BASE_ENV = {'PATH': PATH, 'LC_ALL': 'C.UTF-8'}
BVM = bytes.fromhex('e00100ea')

def run(name, *args, env=None, data=b'', timeout=10):
    p = subprocess.run([str(BIN/name), *map(str,args)], input=data, capture_output=True,
                       env=BASE_ENV if env is None else env, timeout=timeout)
    CHECKS.ok(b'raised ' not in p.stderr and b'CONSTRAINT_ERROR' not in p.stderr, 'unexpected Ada exception')
    return p

def render(data):
    p = subprocess.run([DISPLAY, '--ion'], input=data, capture_output=True, timeout=10)
    CHECKS.ok(p.returncode == 0, p.stderr)
    return p.stdout

def checked(*args, env=None):
    return subprocess.run([str(ROOT/'apps/ion_tools/bin/ion-check'), *map(str,args)],
                          env=BASE_ENV if env is None else env, capture_output=True, timeout=10)

def stat_record(name=b'a)b (c', **changes):
    fields={i:b'0' for i in range(4,25)}
    fields.update({4:b'7',7:b'-1',8:b'-1',9:b'18446744073709551615',14:b'11',15:b'13',
                   16:b'-2',17:b'-3',18:b'20',19:b'-5',20:b'2',22:b'99',23:b'409600',24:b'7'})
    fields.update({int(k):str(v).encode() for k,v in changes.items()})
    return b'123 ('+name+b') S '+b' '.join(fields[i] for i in range(4,25))+b'\n'

def basic():
    for name, variants in [('ion-env',[[],['--raw']]),('ion-proc',[[],['--args']])]:
        help_result=run(name,'--help')
        CHECKS.ok(help_result.returncode==0 and b'command_help_v1' in render(help_result.stdout))
        for variant in variants:
            p=run(name,'--type',*variant)
            repeated=run(name,'--type','--type',*variant,*variant)
            CHECKS.ok(repeated.returncode==0 and repeated.stdout==p.stdout,'repeated options')
            text=render(p.stdout)
            CHECKS.ok(p.returncode==0 and b'command_type_v2' in text and name.encode() in text,p.stderr)
            child=subprocess.Popen([str(BIN/name),'--type',*variant],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,env=BASE_ENV)
            try:
                CHECKS.ok(child.wait(timeout=3)==0,'discovery waited for stdin')
            finally:
                child.stdin.close()
                if child.poll() is None: child.kill(); child.wait()
        for flags in [['--bad'],['--help','--type'],['--args' if name=='ion-env' else '--raw']]:
            p=run(name,*flags)
            CHECKS.ok(p.returncode!=0 and not p.stdout,'invalid option accepted')
    for arg in ['-','-hh','-z']:
        p=run('ion-env','--type',arg)
        CHECKS.ok(p.returncode==0,'single-dash name rejected')
    p=run('ion-env','--type','--','--help','--')
    CHECKS.ok(p.returncode==0,'option after separator')
    for arg in ['-hh','0','-1','x','1.5','2147483648','']:
        p=run('ion-proc','--type',arg)
        CHECKS.ok(p.returncode!=0 and not p.stdout,'invalid PID accepted')
    for arg in ['','A=B']:
        p=run('ion-env','--type',arg)
        CHECKS.ok(p.returncode!=0 and not p.stdout,'invalid variable name accepted')
    for name,arg in [('ion-env','DELIBERATELY_MISSING'),('ion-proc','2147483647')]:
        p=run(name,'--type',arg)
        CHECKS.ok(p.returncode==0,'discovery queried selected object')
        p=run(name,arg)
        CHECKS.ok(p.returncode!=0 and render(p.stdout)==b'','missing selection must fail')
    p=run('ion-env',env={})
    CHECKS.ok(p.returncode==0 and p.stdout==BVM,'empty environment is an empty stream')
    p=run('ion-env',env={'Z':'tail','A':'','--raw':'flag-name'})
    CHECKS.ok(p.returncode==0,p.stderr)
    text=render(p.stdout)
    CHECKS.ok(text.index(b'flag-name')<text.index(b'"A"')<text.index(b'"Z"'),'deterministic environment ordering')
    p=run('ion-env','--','--raw',env={'--raw':'selected'})
    CHECKS.ok(p.returncode==0 and b'selected' in render(p.stdout),'end of options')
    # The invalid value must never appear in diagnostics.
    p=run('ion-env',env={b'BAD':b'fixture-secret\xff',b'GOOD':b'ok'})
    CHECKS.ok(p.returncode!=0 and b'fixture-secret' not in p.stderr and b'UTF-8' in p.stderr)
    CHECKS.ok(b'"GOOD"' in render(p.stdout),'valid records survive a text-mode error')
    p=run('ion-env','--raw',env={b'BAD':b'\xff',b'\xfe':b'value'})
    CHECKS.ok(p.returncode==0,p.stderr)
    pid=os.getpid()
    p=run('ion-proc',pid)
    CHECKS.ok(p.returncode==0 and str(pid).encode() in render(p.stdout),p.stderr)
    p=run('ion-proc','--args',pid,pid)
    text=render(p.stdout)
    CHECKS.ok(p.returncode==0 and text.count(b"'pid':")==1 and b"'args':" in text,'duplicate PIDs are deduplicated')
    p=run('ion-proc')
    CHECKS.ok(p.returncode==0 and b"'pid':" in render(p.stdout),p.stderr)
    p=checked('--run','ion-env','A','::','ion-map','{key:name,value:value}','::','ion-display',env=dict(BASE_ENV,A='fixture'))
    CHECKS.ok(p.returncode==0 and b'fixture' in p.stdout,p.stderr)
    p=checked('ion-env','--raw','::','ion-where','name == "A"')
    CHECKS.ok(p.returncode!=0 and not p.stdout,'raw blob names cannot satisfy string comparison')
    p=checked('--run','ion-proc',pid,'::','ion-where','resident_bytes >= 0','::','ion-project','pid,resident_bytes','::','ion-display')
    CHECKS.ok(p.returncode==0 and str(pid).encode() in p.stdout,p.stderr)
    p=checked('ion-proc','::','ion-map','args')
    CHECKS.ok(p.returncode!=0 and not p.stdout,'args absent from default signature')
    p=checked('ion-proc','--args','::','ion-map','args')
    CHECKS.ok(p.returncode!=0 and not p.stdout,'args optional even when requested')
    p=checked('ion-proc','--args','::','ion-require','args','::','ion-map','args','::','ion-display')
    CHECKS.ok(p.returncode==0,p.stderr)
    # Delimiter handling and malformed-input rejection without live procfs races.
    for name in [b'',b'plain',b'a) b (c',b'line\nname)\t',b'\xff) name']:
        p=subprocess.run([DRIVER],input=stat_record(name),capture_output=True,timeout=5)
        CHECKS.ok(p.returncode==0 and b'CONSTRAINT_ERROR' not in p.stderr,'valid process name rejected')
    good=stat_record()
    for data in [b'',b'123',b'1 (x)',good.replace(b') S ',b') ! '),good.replace(b'123 (',b'0 ('),
                 good[:-8],stat_record(**{'4':-1}),stat_record(**{'23':2**64}),stat_record(**{'24':-1})]:
        p=subprocess.run([DRIVER],input=data,capture_output=True,timeout=5)
        CHECKS.ok(p.returncode!=0 and not p.stdout,'malformed process stat accepted')
    rng=random.Random(813)
    for _ in range(100):
        data=bytes(rng.randrange(256) for _ in range(rng.randrange(0,200)))
        p=subprocess.run([DRIVER],input=data,capture_output=True,timeout=5)
        CHECKS.ok(p.returncode==1 and not p.stdout and not p.stderr,'malformed bytes caused exception')

def reference(oracle):
    from amazon.ion import simpleion
    def values(data): return simpleion.loads(data,single_value=False)
    def validate(contract,data,valid=True):
        if not oracle:return
        with tempfile.TemporaryDirectory() as work:
            c,d=Path(work)/'contract.ion',Path(work)/'data.ion'
            c.write_bytes(contract);d.write_bytes(data)
            p=subprocess.run([oracle,str(c),'output',str(d)],capture_output=True,timeout=10)
            CHECKS.ok((p.returncode==0)==valid,'independent schema validation')
    source={'A':'','B':'new\nline\x1b[31m','UNICODE':'caf\u00e9'}
    p=run('ion-env',env=source)
    CHECKS.ok(p.returncode==0,p.stderr)
    rows=values(p.stdout)
    CHECKS.ok({str(row['name']):str(row['value']) for row in rows}==source,'text environment roundtrip')
    CHECKS.ok(b'\x1b' not in render(p.stdout),'terminal control escaping')
    text_contract=run('ion-env','--type').stdout
    validate(text_contract,p.stdout)
    bad=values(p.stdout);del bad[0]['value']
    validate(text_contract,simpleion.dumps(bad,sequence_as_stream=True),False)
    raw_source={b'RAW\xff':b'value\xfe',b'EMPTY':b'',b'A B':b'with=equals'}
    p=run('ion-env','--raw',env=raw_source)
    CHECKS.ok(p.returncode==0 and {bytes(r['name']):bytes(r['value']) for r in values(p.stdout)}==raw_source,'raw byte roundtrip')
    raw_contract=run('ion-env','--raw','--type').stdout
    validate(raw_contract,p.stdout)
    CHECKS.ok(values(text_contract)[0]['scheme']!=values(raw_contract)[0]['scheme'],'raw option changes type')
    rng=random.Random(293)
    for _ in range(50):
        name=bytes(rng.choice(b'abc ()\n\t\xff') for _ in range(rng.randrange(0,40)))
        selected={4:rng.randrange(2**30),14:rng.randrange(2**64),15:rng.randrange(2**64),
                  20:rng.randrange(1,1000),22:rng.randrange(2**64),23:rng.randrange(2**64),24:rng.randrange(100000)}
        data=stat_record(name,**{str(k):v for k,v in selected.items()})
        p=subprocess.run([DRIVER],input=data,capture_output=True,timeout=5)
        CHECKS.ok(p.returncode==0,'generated stat rejected')
        row,=values(p.stdout)
        CHECKS.ok(bytes(row['name_raw'])==name and int(row['pid'])==123,'independent raw name/PID')
        for key,index in [('ppid',4),('user_ticks',14),('system_ticks',15),('threads',20),('start_ticks',22),('virtual_bytes',23),('resident_pages',24)]:
            CHECKS.ok(int(row[key])==selected[index],f'independent field position {index}')
        CHECKS.ok(int(row['resident_bytes'])==selected[24]*4096,'resident bytes conversion')
        try: text=name.decode('utf-8')
        except UnicodeDecodeError: CHECKS.ok('name' not in row,'invalid UTF-8 name must be absent')
        else: CHECKS.ok(str(row['name'])==text,'text process name roundtrip')
    # A controlled process with deliberately unusual comm/argv bytes.
    script='import ctypes,sys,time; ctypes.CDLL(None).prctl(15,ctypes.c_char_p(bytes.fromhex(sys.argv[1])),0,0,0); print("ready",flush=True); time.sleep(60)'
    for name in [b'a)b (c\n',b'bad\xff)']:
        child=subprocess.Popen([sys.executable,'-c',script,name.hex(),'a b','',b'arg\xff',''],env=BASE_ENV,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        try:
            with selectors.DefaultSelector() as sel:
                sel.register(child.stdout,selectors.EVENT_READ)
                CHECKS.ok(bool(sel.select(timeout=5)),'controlled child failed to start')
            CHECKS.ok(child.stdout.readline()==b'ready\n','controlled child readiness')
            raw_cmdline=(Path('/proc')/str(child.pid)/'cmdline').read_bytes()
            p=run('ion-proc','--args',child.pid)
            CHECKS.ok(p.returncode==0,p.stderr)
            row,=values(p.stdout)
            CHECKS.ok(int(row['pid'])==child.pid and int(row['ppid'])==os.getpid(),'live process identity')
            CHECKS.ok(bytes(row['name_raw'])==name,'live process name bytes')
            CHECKS.ok(int(row['uid'])==os.getuid(),'real UID')
            CHECKS.ok(int(row['page_size'])==os.sysconf('SC_PAGE_SIZE'),'runtime page size')
            CHECKS.ok(int(row['resident_bytes'])==int(row['resident_pages'])*int(row['page_size']),'live memory units')
            CHECKS.ok([bytes(a['raw']) for a in row['args']]==(raw_cmdline[:-1] if raw_cmdline.endswith(b'\0') else raw_cmdline).split(b'\0'),'raw argv bytes and empty args')
            CHECKS.ok(any('text' not in a for a in row['args']),'non-UTF-8 argument text omitted')
            validate(run('ion-proc','--args','--type').stdout,p.stdout)
            p=run('ion-proc',child.pid)
            basic_row,=values(p.stdout)
            CHECKS.ok('args' not in basic_row and int(basic_row['start_ticks'])==int(row['start_ticks']),'default shape and stable start identity')
            validate(run('ion-proc','--type').stdout,p.stdout)
            bad=[basic_row];basic_row['pid']='not an integer'
            validate(run('ion-proc','--type').stdout,simpleion.dumps(bad,sequence_as_stream=True),False)
        finally:
            child.terminate();child.wait(timeout=5)
    # Observe a zombie before reaping it: an empty cmdline is known, not absent.
    child=subprocess.Popen(['/bin/true'],env=BASE_ENV)
    try:
        os.waitid(os.P_PID,child.pid,os.WEXITED | os.WNOWAIT)
        p=run('ion-proc','--args',child.pid)
        row,=values(p.stdout)
        CHECKS.ok(p.returncode==0 and row['state'].text=='Z' and list(row['args'])==[],'zombie arguments are an empty list')
    finally:
        child.wait(timeout=5)
    # Exit races must not corrupt already emitted records or trigger an exception.
    for _ in range(5):
        children=[subprocess.Popen(['/bin/true']) for _ in range(10)]
        try:
            p=run('ion-proc','--args')
            CHECKS.ok(p.returncode==0,p.stderr)
            values(p.stdout)
        finally:
            for child in children:child.wait(timeout=5)

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--reference',action='store_true')
    parser.add_argument('--schema-oracle')
    args=parser.parse_args()
    basic()
    if args.reference:reference(args.schema_oracle)
    CHECKS.passed('system information checks'+(' including independent references' if args.reference else ''))
