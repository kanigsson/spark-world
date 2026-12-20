"""Expression, stream, type-scheme and checked-composition regressions."""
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
BIN = ROOT / 'apps/ion_tools/bin'
FILES = ROOT / 'apps/files/bin/ion-files'
DISPLAY = ROOT / 'apps/display/bin/ion-display'
ENV = dict(os.environ, PATH=os.pathsep.join(map(str, [BIN, FILES.parent, DISPLAY.parent])) + os.pathsep + os.environ['PATH'])
BVM = bytes.fromhex('e00100ea')

def run(tool, *args, data=b'', cwd=None, timeout=10):
    p = subprocess.run([str(BIN / tool), *map(str,args)], input=data, capture_output=True, env=ENV, cwd=cwd, timeout=timeout)
    CHECKS.ok(b'raised ' not in p.stderr, p.stderr)
    return p

def text(data):
    p = subprocess.run([DISPLAY, '--ion'], input=data, capture_output=True, timeout=10)
    CHECKS.ok(p.returncode == 0, p.stderr)
    return p.stdout.decode('ascii')

def pipe(data, *commands):
    for command in commands:
        p = run(command[0], *command[1:], data=data)
        CHECKS.ok(p.returncode == 0, (command, p.stderr))
        data = p.stdout
    return data

def basic():
    for tool, args in [('ion-require',['size']), ('ion-where',['size > 0']), ('ion-project',['path,size']), ('ion-map',['{x: 1}']), ('ion-fold',['--init','0','acc + 1']), ('ion-check',[])]:
        help_result = run(tool, '--help')
        CHECKS.ok(help_result.returncode == 0 and 'command_help_v1' in text(help_result.stdout))
        contract = run(tool, '--type', *args)
        CHECKS.ok(contract.returncode == 0 and 'command_type_v2' in text(contract.stdout) and 'type_scheme_v1' in text(contract.stdout), contract.stderr)
        CHECKS.ok(f"'command': \"{tool}\"" in text(contract.stdout), 'contract executable name')
        CHECKS.ok(f"'command': \"{tool}\"" in text(help_result.stdout), 'help executable name')
        # Discovery must finish while stdin remains open.
        p = subprocess.Popen([str(BIN/tool), '--type', *args], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            CHECKS.ok(p.wait(timeout=3) == 0, 'type discovery waited for stdin')
        finally:
            p.stdin.close()
            if p.poll() is None: p.kill(); p.wait()
    for tool, path in [('ion-files', FILES), ('ion-display', DISPLAY)]:
        contract = subprocess.run([path, '--type'], capture_output=True, timeout=3)
        CHECKS.ok(contract.returncode == 0 and f"'command': \"{tool}\"" in text(contract.stdout), contract.stderr)
    for expr in ['', '"', '(', '{} trailing', '1 +', '1 = 2', '{x:1,x:2}', '[1,"x"]', 'true + 1', 'acc', 'x..y', '1' * 100]:
        p = run('ion-map', '--type', expr)
        CHECKS.ok(p.returncode != 0 and not p.stdout, (expr,p.stderr))
    for args in [[],['--help','--type'],['--not','true'],['--init','0','1']]:
        p=run('ion-map', *args)
        CHECKS.ok(p.returncode != 0 and not p.stdout, args)
    with tempfile.TemporaryDirectory() as temp:
        root=Path(temp)
        (root/'a').write_bytes(b'')
        (root/'b').write_bytes(b'x'*12)
        (root/'dir').mkdir()
        source=subprocess.run([FILES,'--metadata','.'],cwd=root,capture_output=True,check=True).stdout
        output=pipe(source, ('ion-require','size'),('ion-where','size > 0'),('ion-project','path,size'))
        rendered=text(output)
        CHECKS.ok("'size': 12" in rendered and 'filesystem_entry' not in rendered)
        CHECKS.ok("'size': 0" in text(pipe(source,('ion-require','size'),('ion-where','--not','size > 0'))))
        steps=['ion-files','--metadata',temp,'::','ion-require','size','::','ion-where','size > 0','::','ion-project','path,size','::','ion-display']
        checked=run('ion-check', *steps)
        CHECKS.ok(checked.returncode==0 and 'pipeline_check_v1' in text(checked.stdout),checked.stderr)
        executed=run('ion-check','--run',*steps)
        CHECKS.ok(executed.returncode==0 and b"'size': 12" in executed.stdout,executed.stderr)
        invalid=run('ion-check','ion-files','--metadata',temp,'::','ion-where','size > 0','::','ion-display')
        CHECKS.ok(invalid.returncode!=0 and not invalid.stdout and b'stage 2' in invalid.stderr and b'presence' in invalid.stderr,invalid.stderr)
        # A mismatch must prevent any normal stage execution.
        marker=root/'executed'
        spy=root/'source-spy'
        spy.write_text('#!/bin/sh\nfor arg do if [ "$arg" = --type ]; then exec '+str(FILES)+' "$@"; fi; done\nprintf executed > "'+str(marker)+'"\n')
        spy.chmod(0o700)
        p=run('ion-check','--run',spy,'--metadata',temp,'::','ion-where','size > 0')
        CHECKS.ok(p.returncode!=0 and not marker.exists())
        # Shell execution preserves argument bytes, including quote and $().
        payload="literal'$(touch " + str(marker) + ")"
        p=run('ion-check','--run','ion-map','"'+payload+'"','::','ion-display',data=BVM+b'\x20')
        CHECKS.ok(p.returncode==0 and not marker.exists() and b'$(touch' in p.stdout,p.stderr)
        (root/'--type').write_bytes(b'flags are filenames after --')
        p=run('ion-check','--run','ion-files','--','--type','::','ion-display',cwd=root)
        CHECKS.ok(p.returncode==0 and b'--type' in p.stdout,p.stderr)
        p=run('ion-check','--run','ion-check','--run','ion-map','1','::','ion-display',data=BVM+b'\x20')
        CHECKS.ok(p.returncode==0 and p.stdout==b'1\n',p.stderr)
        # Discovery bounds must fail before normal execution starts.
        bounded=root/'bounded-source'
        for behavior,diagnostic in [('import time; time.sleep(10)','5 seconds'),
                                    ('sys.stdout.buffer.write(b"x" * (1024*1024+1))','RESOURCE_LIMIT')]:
            bounded.write_text('#!'+sys.executable+'\nimport sys\nfrom pathlib import Path\n'
              'if "--type" in sys.argv:\n    '+behavior+'\nelse:\n    Path('+repr(str(marker))+').touch()\n')
            bounded.chmod(0o700)
            p=run('ion-check','--run',bounded,timeout=9)
            CHECKS.ok(p.returncode!=0 and not p.stdout and not marker.exists() and diagnostic.encode() in p.stderr,p.stderr)
        # A discovery stage must not consume the checked pipeline's stdin.
        # The child writes diagnostics separately and exits with a known code.
        stage = root / 'discovery'
        contract = run('ion-map', '--type', 'input').stdout
        wire = root / 'signature.ion'
        stage.write_text(
            f'#!{sys.executable}\nimport sys\nfrom pathlib import Path\n'
            'if "--type" in sys.argv:\n'
            '    assert sys.stdin.buffer.read() == b""\n'
            '    print("queried", file=sys.stderr)\n'
            f'    sys.stdout.buffer.write(Path({str(wire)!r}).read_bytes())\n'
            'else:\n'
            '    sys.stdout.buffer.write(sys.stdin.buffer.read())\n'
            '    sys.exit(37)\n')
        stage.chmod(0o700)
        wire.write_bytes(contract)
        sample = BVM + b'\x20'
        p = run('ion-check', '--run', stage, data=sample)
        CHECKS.ok(p.returncode == 37 and p.stdout == sample and p.stderr == b'queried\n', p.stderr)
        for bad in (contract + contract, contract[:-1], contract + b'\xe0'):
            wire.write_bytes(bad)
            p = run('ion-check', '--run', stage, data=sample)
            CHECKS.ok(p.returncode == 1 and not p.stdout and b'stage 1' in p.stderr, p.stderr)
        # Querying types works from an unwritable working directory.
        p=run('ion-check','ion-map','1','::','ion-display',cwd='/usr/bin')
        CHECKS.ok(p.returncode==0,p.stderr)
    help_result=run('ion-fold','--help')
    help_text=subprocess.run([DISPLAY],input=help_result.stdout,capture_output=True,check=True).stdout
    CHECKS.ok(b'--init INIT' in help_text,help_text)
    for args in [['--unknown'],['--help','--unknown'],['ion-map','1','::']]:
        p=run('ion-check',*args)
        CHECKS.ok(p.returncode!=0 and not p.stdout,p.stderr)
    result=run('ion-map','input',data=BVM+b'\x20'+BVM+b'\x11')
    CHECKS.ok(result.returncode==0 and text(result.stdout)=='0\ntrue\n')
    # A complete result must be visible before EOF.
    p=subprocess.Popen([str(BIN/'ion-map'),'input'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        p.stdin.write(BVM+b'\x20');p.stdin.flush()
        with selectors.DefaultSelector() as sel:
            sel.register(p.stdout,selectors.EVENT_READ)
            CHECKS.ok(bool(sel.select(timeout=3)),'map waited for EOF')
        p.stdin.close()
        CHECKS.ok(p.wait(timeout=3)==0)
    finally:
        if p.poll() is None:p.kill();p.wait()


def reference():
    from amazon.ion import simpleion
    from amazon.ion.equivalence import ion_equals
    # The C reader has a lower annotation limit than our public codec limit.
    simpleion.c_ext = False
    def binary(s):
        return simpleion.dumps(simpleion.loads(s,single_value=False),sequence_as_stream=True)
    def values(data):
        return simpleion.loads(data,single_value=False)
    def apply(tool, expr, source, *args):
        p=run(tool,*args,expr,data=binary(source))
        CHECKS.ok(p.returncode==0,p.stderr)
        return values(p.stdout)
    data='tag::{x:1,extra:[1,2d0,3e0],nested:{a:"hi"}} tag::{x:4,raw:{{/wA=}}}'
    p=run('ion-where','x > 2',data=binary(data))
    CHECKS.ok(p.returncode==0 and ion_equals(values(p.stdout),values(binary(data))[1:]),p.stderr)
    p=run('ion-map','input',data=binary('null null.int [1,2] {x:1} foo::bar 1d999 123456789012345678901234567890'))
    CHECKS.ok(p.returncode==0 and ion_equals(values(p.stdout),values(binary('null null.int [1,2] {x:1} foo::bar 1d999 123456789012345678901234567890'))),p.stderr)
    rows=apply('ion-require','x','{} {x:null} {x:null.int} {x:1}')
    CHECKS.ok(len(rows)==3 and all('x' in r for r in rows))
    rows=apply('ion-project','x','tag::{x:1,z:2} {z:3} {x:null}')
    CHECKS.ok(len(rows)==3 and not rows[0].ion_annotations and list(rows[1].keys())==[])
    rows=apply('ion-map','{nested:input, twice:x * 2, flag:x > 1}','a::{x:2,z:[1,2]}')
    CHECKS.ok(rows[0]['twice']==4 and bool(rows[0]['flag']) and rows[0]['nested'].ion_annotations)
    CHECKS.ok(apply('ion-map','[x,x + 1]','{x:3}')[0]==[3,4])
    CHECKS.ok(ion_equals(apply('ion-where','has(x)','{} {x:null} {x:1}'), values(binary('{x:null} {x:1}'))))
    for source in ['{x:1,x:2}','[{x:1,x:2}]','{nested:{x:1,x:2}}']:
        p=run('ion-map','input',data=binary(source))
        CHECKS.ok(p.returncode!=0 and not values(p.stdout),p.stderr)
    # Comparison preserves arbitrary precision; arithmetic has an explicit range.
    CHECKS.ok(len(apply('ion-where','x > 9223372036854775807','{x:9223372036854775808} {x:0}'))==1)
    for expr,expected in [('1+2*3',7),('-(1+2)',-3),('not false',True),('5/2',2),('-5%2',-1),('-9223372036854775808',-2**63),('-9223372036854775808 * 1',-2**63)]:
        CHECKS.ok(apply('ion-map',expr,'0')[0]==expected,(expr,expected))
    for expr in ['9223372036854775807 + 1','-9223372036854775808 - 1','-(-9223372036854775808)','-9223372036854775808 / -1','9223372036854775807 * 2','1/0']:
        p=run('ion-map',expr,data=binary('0'))
        CHECKS.ok(p.returncode!=0 and not values(p.stdout), (expr,p.stderr))
    CHECKS.ok(apply('ion-map','false and (1/0 == 0)','0')[0]==False)
    CHECKS.ok(apply('ion-map','true or (1/0 == 0)','0')[0]==True)
    for op in ['==','!=','<','<=','>','>=']:
        for x,y in [(-10,-3),(0,0),(1,100),(2**80,2**100),(-2**100,-2**80)]:
            result=apply('ion-where',f'x {op} y',f'{{x:{x},y:{y}}}')
            CHECKS.ok(bool(result)==eval(f'x {op} y'),(x,op,y))
    for source in ['{x:"str"}','{}','{x:null}']:
        p=run('ion-where','x > 1',data=binary(source))
        CHECKS.ok(p.returncode!=0,p.stderr)
    CHECKS.ok(ion_equals(apply('ion-where','x == null','{x:null} {x:1} {x:"a"}'), values(binary('{x:null}'))))
    p=run('ion-fold','--init','{sum:0,count:0}','{sum:acc.sum+x,count:acc.count+1}',data=binary('{x:2} {x:3}'))
    CHECKS.ok(p.returncode==0 and values(p.stdout)[0]['sum']==5 and values(p.stdout)[0]['count']==2,p.stderr)
    p=run('ion-fold','--init','{sum:0}','acc',data=binary('null 1 []'))
    CHECKS.ok(p.returncode==0 and values(p.stdout)[0]['sum']==0,p.stderr)
    p=run('ion-fold','--init','"seed"','acc',data=BVM)
    CHECKS.ok(p.returncode==0 and values(p.stdout)==['seed'],p.stderr)
    for init,step in [('0','"wrong"'),('input','acc'),('acc','acc')]:
        p=run('ion-fold','--type','--init',init,step)
        CHECKS.ok(p.returncode!=0 and not p.stdout,p.stderr)
    # Arbitrary annotations survive both container and scalar copying.
    annotations='::'.join('a'+str(i) for i in range(32))+'::'
    source=annotations+'{nested:'+annotations+'123456789012345678901234567890}'
    p=run('ion-map','{literal:\'new\', copied:input}',data=binary(source))
    CHECKS.ok(p.returncode==0 and ion_equals(values(p.stdout)[0]['copied'],values(binary(source))[0]),p.stderr)
    # Contexts differ when literals and prior accumulator values introduce symbols.
    source='left::{v:one} right::{v:two} third::{v:three}'
    p=run('ion-fold','--init',"{current:'seed',previous:'start'}",'{current:input,previous:acc.current}',data=binary(source))
    CHECKS.ok(p.returncode==0 and ion_equals(values(p.stdout)[0]['current'],values(binary(source))[2])
              and ion_equals(values(p.stdout)[0]['previous'],values(binary(source))[1]),p.stderr)
    # Signed arithmetic checked against a separate Python model.
    rng=random.Random(427)
    for _ in range(40):
        x,y=rng.randint(-(2**63),2**63-1),rng.randint(-(2**63),2**63-1)
        op=rng.choice(['+','-','*','/','%'])
        div=(abs(x)//abs(y))*(-1 if (x<0)!=(y<0) else 1) if y else 0
        expected={'+':x+y,'-':x-y,'*':x*y,'/':div,'%':x-div*y}[op]
        p=run('ion-map',f'x {op} y',data=binary(f'{{x:{x},y:{y}}}'))
        if y==0 and op in ['/', '%'] or not -(2**63)<=expected<2**63:
            CHECKS.ok(p.returncode!=0 and not values(p.stdout),(x,op,y,p.stderr))
        else:
            CHECKS.ok(p.returncode==0 and values(p.stdout)[0]==expected,(x,op,y,p.stderr))
    # Independent presence/nullability compatibility matrix, using foreign contracts.
    with tempfile.TemporaryDirectory() as temp:
        root=Path(temp)
        def contract(element, inp='unused', quantified='[]', aliases='[]'):
            return binary('command_type_v2::{protocol_version:2,command:"foreign",'
              'stdin:{mode:unused},stdout:{encoding:ion_binary_1_0,scheme:output},'
              'scheme:type_scheme_v1::{forall:'+quantified+',aliases:'+aliases+',stdin:'+inp+
              ',stdout:stream::{element:'+element+'}},schemas:[]}')
        def producer(payload):
            (root/'contract.ion').write_bytes(payload)
            tool=root/'producer'
            tool.write_text('#!/bin/sh\nexec cat "'+str(root/'contract.ion')+'"\n')
            tool.chmod(0o700)
            return tool
        def record(typ,presence):
            return 'record::{fields:[{name:"x",value:'+typ+',presence:'+presence+'}],rest:closed}'
        for presence in ['required','optional','absent']:
            for typ in ['int','string','any',"'null'",'nullable::{element:int}']:
                tool=producer(contract(record(typ,presence)))
                for expr,accepts in [('x > 0',presence=='required' and typ=='int'),
                                     ('has(x)',True),('x == null',presence=='required')]:
                    p=run('ion-check',tool,'::','ion-where',expr)
                    CHECKS.ok((p.returncode==0)==accepts,(presence,typ,expr,p.stderr))
                p=run('ion-check',tool,'::','ion-require','x','::','ion-where','x > 0')
                CHECKS.ok((p.returncode==0)==(presence=='absent' or typ=='int'),(presence,typ,p.stderr))
                p=run('ion-check',tool,'::','ion-project','x','::','ion-where','x > 0')
                CHECKS.ok((p.returncode==0)==(presence=='required' and typ=='int'),(presence,typ,p.stderr))
        for element,expr,accepts in [('bool','input == input',True),('bool','input < input',False),
                                    ('int','input == input',True),('blob','input == input',False),
                                    ('any','input == input',False),('string','input < input',True)]:
            p=run('ion-check',producer(contract(element)),'::','ion-where',expr)
            CHECKS.ok((p.returncode==0)==accepts,(element,expr,p.stderr))
        # Re-serialize composed schemes and check that substitutions and domains survive.
        p=run('ion-check','--type','--run','ion-where','x == y','::','ion-project','x')
        CHECKS.ok(p.returncode==0,p.stderr)
        p=run('ion-check',producer(p.stdout),'::','ion-map','x + 1')
        CHECKS.ok(p.returncode==0,p.stderr)
        malformed=[
          contract('record::{fields:[{value:int,presence:required}],rest:closed}'),
          contract('record::{fields:[{name:7,value:int,presence:required}],rest:closed}'),
          contract('record::{fields:[],rest:closed,unknown_constraint:true}'),
          contract('type_var::{id:4}'),
          contract('row_var::{id:4}',quantified='[{id:4,kind:row,lacks:[]}]'),
          contract('type_var::{id:4}',quantified='[{id:4,kind:type},{id:4,kind:type}]'),
          contract('type_var::{id:4}',quantified='[{id:4,kind:type,allows:[]}]'),
          contract('type_var::{id:4}',quantified='[{id:4,kind:type,lacks:["x"]}]'),
          contract('ref::{id:4}',aliases='[{id:4,name:"Loop",body:ref::{id:4}}]'),
          contract('ref::{id:4}',aliases='[{id:4,name:null,body:int}]'),
          contract('int').replace(b'command_type_v2',b'command_type_v1'),
        ]
        for payload in malformed:
            p=run('ion-check',producer(payload),'::','ion-display')
            CHECKS.ok(p.returncode!=0 and not p.stdout,p.stderr)
        payload=values(contract('int'))[0]
        payload['protocol_version']=3
        p=run('ion-check',producer(simpleion.dumps(payload)),'::','ion-display')
        CHECKS.ok(p.returncode!=0 and b'version' in p.stderr,p.stderr)
        payload['protocol_version']=2
        payload['stdout']['encoding']=simpleion.loads('text_utf8')
        p=run('ion-check',producer(simpleion.dumps(payload)),'::','ion-display')
        CHECKS.ok(p.returncode!=0 and b'transport' in p.stderr,p.stderr)
    p=run('ion-check','ion-files','--tree','--metadata','.','::','ion-require','size','::','ion-project','path,size','::','ion-display')
    CHECKS.ok(p.returncode==0,p.stderr)
    p=run('ion-check','ion-map','{outer:{x:1},spare:true}','::','ion-require','outer.x','::','ion-map','{x:outer.x,spare:spare}')
    CHECKS.ok(p.returncode==0,p.stderr)
    nested=apply('ion-require','outer.x','{} {outer:{}} tag::{outer:{x:null,extra:2},other:3}')
    CHECKS.ok(len(nested)==1 and nested[0]['other']==3 and nested[0]['outer']['extra']==2 and nested[0].ion_annotations)
    # Bounded expressions and malformed tokens must return diagnostics, never crash.
    for expr in ['('*40+'1'+')'*40, '1+'*130+'1', 'x'*129, ' '*8193, '{"a":1,"a":2}']:
        p=run('ion-map','--type',expr)
        CHECKS.ok(p.returncode!=0 and not p.stdout,(expr[:30],p.stderr))
    p=run('ion-where','x < y',data=binary('{x:false,y:true}'))
    CHECKS.ok(p.returncode!=0 and not values(p.stdout),p.stderr)
    # Fresh type/presence variables at every imported signature.
    p=run('ion-check','ion-files','--metadata','.','::','ion-require','size','::','ion-project','size','::','ion-map','size + 1','::','ion-fold','--init','0','acc + input','::','ion-display')
    CHECKS.ok(p.returncode==0,p.stderr)
    p=run('ion-check','ion-map','{a:1}','::','ion-where','a == "x"')
    CHECKS.ok(p.returncode!=0,p.stderr)
    p=run('ion-check','--type','--run','ion-map','{x:1}','::','ion-project','x')
    CHECKS.ok(p.returncode==0 and values(p.stdout)[0]['protocol_version']==2,p.stderr)

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--reference',action='store_true')
    args=parser.parse_args()
    basic()
    if args.reference: reference()
    CHECKS.passed('Ion manipulation and checked-pipeline checks')
