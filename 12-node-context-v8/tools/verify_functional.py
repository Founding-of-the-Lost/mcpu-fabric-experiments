"""Functional-only milestone; never emits a programming authorization manifest."""
from pathlib import Path
import os,json,re,hashlib,datetime
s=Path('/mnt/c/Users/user/AppData/Local/Temp/mcpu-context-v8');r=Path(os.environ.get('MCPU_BUILD_ROOT','/opt/mcpu-context-v8'))
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):
 b=p.read_bytes();return b.decode('utf-16' if b[:2] in (b'\xff\xfe',b'\xfe\xff') else 'utf-8-sig')
inputs={}
for manifest in ('VALIDATION-INPUTS.json','MEMORY-APP-INPUTS.json','MEMORY-CLIENT-INPUTS.json'):
 p=s/'artifacts'/manifest;m=json.loads(p.read_text());assert m['candidate']==5
 for name,want in m['files'].items():
  assert sha(s/name)==want,(manifest,name)
  if name.startswith('rtl/') or name=='openxc7.xdc' or (name.startswith('tests/') and Path(name).suffix in ('.sv','.txt')):assert sha(r/name)==want,('Linux input mismatch',name)
 inputs[manifest]=sha(p)
sets=[('icarus',r,'test-','nodes legacy bounded safety transport memory stress routing resume prefetch prefetch_stress prefetch_stop contexts context_adversarial context_bounded context_fill context_routing context_stress context_notify memory_self_test'),('xsim',s,'xsim-','nodes legacy benchmark safety contexts context_adversarial context_bench context_stress context_fill context_routing context_notify memory_self_test')]
pending=[];logs={}
for backend,root,prefix,names in sets:
 for name in names.split():
  p=root/'logs'/f'{prefix}{name}.log'
  if not p.exists():pending.append(f'{backend}/{name}');continue
  t=read(p);assert not re.search(r'(?im)^\s*(fatal|error):',t),(backend,name,'fatal assertion')
  marker=re.findall(r'\$display\("(ALL_[A-Z0-9_]+)',(s/'tests'/f'tb_{name}.sv').read_text());assert len(marker)==1
  if marker[0] not in t:pending.append(f'{backend}/{name}');continue
  manifest='MEMORY-APP-INPUTS.json' if name=='memory_self_test' else 'VALIDATION-INPUTS.json'
  assert p.stat().st_mtime>=(s/'artifacts'/manifest).stat().st_mtime,(backend,name,'stale log')
  logs[f'{backend}/{name}']=dict(sha256=sha(p),marker=marker[0],clock_assertions=t.count('TICK_CLOCK_PASS'))
for name,n in [('mutation-audit.json',6),('prefetch-mutation-audit.json',6),('context-mutation-audit.json',8)]:
 data=json.loads((r/'artifacts'/name).read_text());assert len(data)==n and all(x['detected'] and x['returncode']!=0 for x in data)
assert '20 passed; 0 failed' in read(s/'logs/rust-tests-final.log')
assert 'Finished' in read(s/'logs/clippy-final.log') and not re.search(r'(?im)^error',read(s/'logs/clippy-final.log'))
if pending:print('FUNCTIONAL_PENDING',','.join(pending));raise SystemExit(2)
result=dict(candidate=5,verified_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),scope='Functional verification only. Final routed timing, bitstream gates and physical validation remain separate.',validation_inputs=inputs,tests=logs,rust_unit_tests=20,deliberate_faults_detected=20,physical_v8_programmed=False)
(r/'artifacts/FUNCTIONAL-VERIFIED.json').write_text(json.dumps(result,indent=2)+'\n')
print('ALL_FUNCTIONAL_GATES_PASS suites=32 mutants=20 rust_tests=20; NOT_A_PROGRAMMING_AUTHORIZATION')