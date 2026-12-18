"""Fail-closed candidate11 preprogram gate. No hardware writes."""
from pathlib import Path
import json,re,hashlib,datetime,sys,shutil
S=Path(__file__).resolve().parent;R=Path(r'\\wsl.localhost\Ubuntu\opt\mcpu-context-v8-candidate11');C=Path(r'\\wsl.localhost\Ubuntu\opt\mcpu-c11-check-cache')
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):
 b=p.read_bytes();return b.decode('utf-16' if b[:2] in [b'\xff\xfe',b'\xfe\xff'] else 'utf-8-sig')
def passed(t,marker):return bool(re.search(r'^'+re.escape(marker)+r'\b',t,re.M)) and not re.search(r'^\s*(FATAL|Fatal|ERROR|Error):',t,re.M)
if (S/'artifacts/PHYSICAL-REJECTED.json').exists():print('REJECTED_PHYSICAL_CANDIDATE_NO_REDEPLOY');raise SystemExit(1)
if not (S/'XSIM-REMAINING.json').exists() or not (R/'artifacts/BITSTREAM-ASSEMBLY.json').exists():print('PENDING_CLEAN_XSIM_OR_ASSEMBLY');raise SystemExit(2)
bind=json.loads((R/'artifacts/EXPERIMENT-INPUTS.json').read_text());assert bind['candidate']==11
for n,h in bind['files'].items():assert sha(R/n)==h,('changed frozen input',n)
deploy=json.loads((S/'artifacts/DEPLOYMENT-INPUTS.json').read_text());assert deploy['candidate']==11
for n,h in deploy['files'].items():assert sha(S/n)==h,('changed deployment input',n)
for p in (R/'rtl').glob('*.v'):assert sha(p)==sha(S/'rtl'/p.name)
assert sha(S/'openxc7.xdc')==sha(R/'openxc7.xdc')
for p in (R/'tests').iterdir():
 if p.is_file() and p.suffix in ['.txt','.sv']:assert sha(p)==sha(S/'tests'/p.name),('different test input',p.name)
flow=json.loads((R/'artifacts/FRESH-ROUTE.json').read_text());assert flow['returncode']==0 and flow['final_timing_pass'] and not flow['timed_out']
for n,h in flow['inputs'].items():assert sha(R/n)==h
route=R/'routes/fresh-seed3';assert flow['route_log_sha256']==sha(route/'route.log')
clocks=json.loads((route/'routing.json').read_text())['fmax'];assert clocks and all(t['constraint']>=50 and t['achieved']>=t['constraint'] for t in clocks.values())
assert sha(R/'routing.json')==sha(route/'routing.json') and sha(R/'bank.fasm')==sha(route/'bank.fasm')
audit=json.loads((R/'artifacts/CARRY-CONSTANT-AUDIT.json').read_text());assert audit['verified'] and len(audit['unrouted_dontcare_pins'])==audit['expected_unrouted_dontcare_count'] and audit['route_log_sha256']==sha(route/'route.log') and audit['placed_json_sha256']==sha(R/'placed.json')
resources=json.loads((R/'artifacts/resource-audit.json').read_text());assert resources['clock_domains']==1 and resources['primitives']['RAMB36E1']==32 and not resources['unclassified_warnings']
assembly=json.loads((R/'artifacts/BITSTREAM-ASSEMBLY.json').read_text());assert assembly['bitread_completed']
for n,h in assembly['files'].items():assert sha(R/n)==h
assert (R/'artifacts/mcpu_banked.bit').stat().st_size>1000000
assert bytes.fromhex('aa995566') in (R/'artifacts/mcpu_banked.bit').read_bytes()
icarus='nodes legacy bounded safety transport memory stress routing resume prefetch prefetch_stress prefetch_stop contexts context_adversarial context_bounded context_fill context_routing context_stress context_notify memory_self_test counter_transition'.split();logs={};found={}
for f in C.glob('*/result.json'):
 data=json.loads(f.read_text());name=data['name']
 if name not in icarus:continue
 if data['returncode']!=0 or not all((R/n).is_file() and sha(R/n)==h for n,h in data['spec']['files'].items()):continue
 log=f.parent/'run.log';assert sha(log)==data['log_sha256'];tb=(R/f'tests/tb_{name}.sv').read_text();markers=re.findall(r'\$display\("(ALL_[A-Z0-9_]+)',tb);assert len(markers)==1
 assert passed(log.read_text(),markers[0]),('icarus',name);found[name]=sha(log);shutil.copy2(log,S/'logs'/('icarus-'+name+'.log'));logs['icarus/'+name]=dict(sha256=sha(log),marker=markers[0],receipt_sha256=sha(f))
assert set(found)==set(icarus),('missing Icarus suites',set(icarus)-set(found))
xsim='nodes legacy benchmark safety contexts context_adversarial context_bench context_stress context_fill context_routing context_notify memory_self_test counter_transition'.split()
selected=json.loads((S/'XSIM-SELECTED.json').read_text());remaining=json.loads((S/'XSIM-REMAINING.json').read_text());assert set(selected['passed']+remaining['passed'])==set(xsim);assert remaining['rtl_sha256']==sha(S/'rtl/fabric_engine.v')
for receipt in [selected,remaining]:
 assert receipt['rtl_sha256']==sha(S/'rtl/fabric_engine.v')
 assert len(receipt['passed'])==len(set(receipt['passed']))
 assert {x['name'] for x in receipt['results']}==set(receipt['passed'])
 assert all(set(x['native_returncodes'])=={'xvlog','xelab','xsim'} and all(rc==0 for rc in x['native_returncodes'].values()) for x in receipt['results'])
for name in xsim:
 markers=re.findall(r'\$display\("(ALL_[A-Z0-9_]+)',(S/f'tests/tb_{name}.sv').read_text());assert len(markers)==1
 p=S/'logs'/f'xsim-{name}-xsim.log';t=read(p);assert passed(t,markers[0]),('xsim',name)
 assert p.stat().st_mtime>=(S/'rtl/fabric_engine.v').stat().st_mtime
 logs['xsim/'+name]=dict(sha256=sha(p),marker=markers[0],clock_assertions=t.count('TICK_CLOCK_PASS'))
for name,count in [('mutation-audit.json',6),('prefetch-mutation-audit.json',6),('context-mutation-audit.json',8),('counter-mutation-audit.json',2),('mode-mutation-audit.json',1)]:
 data=json.loads((R/'artifacts'/name).read_text());assert len(data)==count and all(x['detected'] and x['returncode']!=0 for x in data)
roundtrip=json.loads((R/'artifacts/FRAME-ROUNDTRIP.json').read_text());assert roundtrip['verified'] and roundtrip['deliberate_bit_change_detected'];assert roundtrip['files']['artifacts/mcpu_banked.bit']==sha(R/'artifacts/mcpu_banked.bit')
for name,digest in roundtrip['files'].items():assert sha(R/name)==digest,('changed frame roundtrip input',name)
assert '20 passed; 0 failed' in read(S/'logs/rust-tests-final.log')
clippy=read(S/'logs/clippy-final.log');assert 'Finished' in clippy and not re.search(r'^error',clippy,re.M)
files={n:sha(R/n) for n in ['rtl/fabric_engine.v','rtl/bank_top.v','rtl/mcpu_uart.v','openxc7.xdc','bank.json','bank.fasm','routing.json','artifacts/mcpu_banked.bit']}
for name in ['mcpu-node-fabric.exe','contexts.exe','lossless.exe','memory-self-test.exe']:files['windows/artifacts/'+name]=sha(S/'artifacts'/name)
result=dict(candidate=11,verified_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),scope='Preprogram gates only; no physical result',clocks=clocks,files=files,simulations=logs,mutants_detected=23,gate_source_sha256=sha(Path(__file__)),experimental_inputs_sha256=sha(R/'artifacts/EXPERIMENT-INPUTS.json'),deployment_inputs_sha256=sha(S/'artifacts/DEPLOYMENT-INPUTS.json'))
for name in ['mcpu_banked.bit','resource-audit.json','CARRY-CONSTANT-AUDIT.json','BITSTREAM-ASSEMBLY.json']:shutil.copy2(R/'artifacts'/name,S/'artifacts'/name)
(S/'artifacts/PREPROGRAM-VERIFIED.json').write_text(json.dumps(result,indent=2)+'\n');print('ALL_C11_PREPROGRAM_GATES_PASS',json.dumps(clocks))
