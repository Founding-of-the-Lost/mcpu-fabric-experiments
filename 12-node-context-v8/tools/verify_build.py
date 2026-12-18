"""Fail-closed v8 acceptance gate. Does not program hardware."""
from pathlib import Path
import os
import json,hashlib,re,datetime
r=Path(os.environ.get('MCPU_BUILD_ROOT','/opt/mcpu-context-v8'))
s=Path('/mnt/c/Users/user/AppData/Local/Temp/mcpu-context-v8')
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):
 b=p.read_bytes();return b.decode('utf-16' if b[:2] in (b'\xff\xfe',b'\xfe\xff') else 'utf-8-sig')
binding=json.loads((s/'artifacts/VALIDATION-INPUTS.json').read_text())
assert binding['candidate']==5
for name,want in binding['files'].items():
 assert sha(s/name)==want,('changed validation input',name)
 if name.startswith('rtl/') or name=='openxc7.xdc' or (name.startswith('tests/') and Path(name).suffix in ('.sv','.txt')):
  assert sha(r/name)==want,('different Linux validation input',name)
for checksum in ('NETLIST-SHA256SUMS','BUILD-SHA256SUMS'):
 for line in (r/'artifacts'/checksum).read_text().splitlines():
  want,name=line.split(maxsplit=1);assert sha(r/name)==want,(checksum,name)
clocks=json.loads((r/'routing.json').read_text())['fmax']
assert clocks and all(t['constraint']>=50 and t['achieved']>=t['constraint'] for t in clocks.values()),clocks
assert (r/'artifacts/mcpu_banked.bit').stat().st_size>1000000
assert (r/'bank.fasm').stat().st_size>10000
resources=json.loads((r/'artifacts/resource-audit.json').read_text())
assert resources['clock_domains']==1 and resources['primitives']['RAMB36E1']==32
assert not resources['unclassified_warnings']
icarus='nodes legacy bounded safety transport memory stress routing resume prefetch prefetch_stress prefetch_stop contexts context_adversarial context_bounded context_fill context_routing context_stress context_notify'.split()
xsim='nodes legacy benchmark safety contexts context_adversarial context_bench context_stress context_fill context_routing context_notify'.split()
logs={}
for suite,names,root,prefix in [('icarus',icarus,r,'test-'),('xsim',xsim,s,'xsim-')]:
 for name in names:
  tb=(s/f'tests/tb_{name}.sv').read_text()
  markers=re.findall(r'\$display\("(ALL_[A-Z0-9_]+)',tb)
  assert len(markers)==1,(name,markers)
  p=root/f'logs/{prefix}{name}.log';text=read(p)
  assert p.stat().st_mtime>=(s/'artifacts/VALIDATION-INPUTS.json').stat().st_mtime,(suite,name,'log predates frozen candidate5 inputs')
  assert markers[0] in text,(suite,name,'not complete')
  assert not re.search(r'(?im)^\s*(FATAL|ERROR):',text),(suite,name,'failure')
  logs[f'{suite}/{name}']=dict(sha256=sha(p),marker=markers[0],clock_assertions=text.count('TICK_CLOCK_PASS'))
for name,count in [('mutation-audit.json',6),('prefetch-mutation-audit.json',6),('context-mutation-audit.json',8)]:
 data=json.loads((r/'artifacts'/name).read_text());assert len(data)==count and all(x['detected'] and x['returncode']!=0 for x in data),(name,data)
rust=read(s/'logs/rust-tests-final.log');assert '20 passed; 0 failed' in rust
clippy=read(s/'logs/clippy-final.log');assert 'Finished' in clippy and not re.search(r'(?im)^error',clippy)
files={name:sha(r/name) for name in ('rtl/fabric_engine.v','rtl/bank_top.v','rtl/mcpu_uart.v','openxc7.xdc','bank.json','bank.fasm','artifacts/mcpu_banked.bit','routing.json')}
for name in ('artifacts/mcpu-node-fabric.exe','artifacts/contexts.exe','artifacts/lossless.exe','artifacts/memory-self-test.exe'):
 assert (s/name).exists();files['windows/'+name]=sha(s/name)
for manifest in ('MEMORY-APP-INPUTS.json','MEMORY-CLIENT-INPUTS.json'):
 app=json.loads((s/'artifacts'/manifest).read_text());assert app['candidate']==5
 for name,want in app['files'].items():assert sha(s/name)==want,(manifest,name)
for root,prefix in ((r,'test-'),(s,'xsim-')):
 p=root/f'logs/{prefix}memory_self_test.log';text=read(p)
 assert 'ALL_MEMORY_SELF_TEST_PASS commands=808' in text and not re.search(r'(?im)^\s*(FATAL|ERROR):',text)
 assert p.stat().st_mtime>=(s/'artifacts/MEMORY-APP-INPUTS.json').stat().st_mtime
 logs[prefix+'memory_self_test']=dict(sha256=sha(p),marker='ALL_MEMORY_SELF_TEST_PASS',clock_assertions=text.count('TICK_CLOCK_PASS'))
result=dict(candidate=5,verified_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),scope='Pre-program source, functional, negative-control and final 50MHz timing gates; no physical result',clocks=clocks,files=files,validation_inputs_sha256=sha(s/'artifacts/VALIDATION-INPUTS.json'),simulations=logs,mutants_detected=20)
(r/'artifacts/PREPROGRAM-VERIFIED.json').write_text(json.dumps(result,indent=2)+'\n')
print('ALL_V8_PREPROGRAM_GATES_PASS',json.dumps(clocks))