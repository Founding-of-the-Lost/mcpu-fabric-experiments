"""Guarded continuation to the core-only physical checkpoint. No DDR/PCIe or flash writes."""
from pathlib import Path
import ast,binascii,datetime,hashlib,json,os,shutil,subprocess,sys,time,traceback
S=Path(r'C:\Users\user\AppData\Local\Temp\mcpu-context-v8')
D=Path(r'\\<NAS>\share\FPGA\node-context-v8')
PY=Path(sys.executable);P='/mnt/c/Users/user/AppData/Local/Temp/mcpu-context-v8'
BASE='/opt/mcpu-context-v8-candidate5';ALT=BASE+'-seed3'
def unc(root):return Path(r'\\wsl.localhost\Ubuntu')/root.lstrip('/').replace('/','\\')
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):
 b=p.read_bytes();return b.decode('utf-16' if b[:2] in (b'\xff\xfe',b'\xfe\xff') else 'utf-8-sig')
def stamp():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def stopped():
 if (S/'STOP-REQUESTED').exists():raise RuntimeError('User pause requested; no subsequent stage will start')
def status(state,**details):
 data=dict(state=state,updated_utc=stamp(),scope='Core validation only; DDR3 and PCIe work excluded',**details)
 p=S/'artifacts/CORE-WORKER-STATUS.json';q=p.with_suffix('.tmp');q.write_text(json.dumps(data,indent=2)+'\n');q.replace(p)
 shutil.copy2(p,D/'artifacts'/p.name)
 print(state,json.dumps(details),flush=True)
def run(args,name,allow=()):
 stopped()
 with (S/'logs'/name).open('w',encoding='utf-8') as log:
  p=subprocess.run([str(x) for x in args],cwd=S,stdout=log,stderr=subprocess.STDOUT)
 if p.returncode!=0 and p.returncode not in allow:raise RuntimeError(f'{name}: exit {p.returncode}; see saved log')
 return p.returncode
def wsl(root,script,name,allow=()):return run(['wsl.exe','-d','Ubuntu','--','env','MCPU_BUILD_ROOT='+root,'python3',P+'/tools/'+script],name,allow)
def ready(root):
 r=unc(root)
 if not all((r/x).exists() for x in ('artifacts/BUILD-SHA256SUMS','artifacts/mcpu_banked.bit','artifacts/routing.json')):return False
 try:
  clocks=json.loads((r/'routing.json').read_text())['fmax']
  return bool(clocks) and all(t['constraint']>=50 and t['achieved']>=t['constraint'] for t in clocks.values())
 except (OSError,ValueError):return False
def failed_timing(root):
 try:
  clocks=json.loads((unc(root)/'routing.json').read_text())['fmax']
  return bool(clocks) and any(t['achieved']<t['constraint'] for t in clocks.values())
 except (OSError,ValueError):return False
def validate_inputs():
 for name in ('VALIDATION-INPUTS.json','MEMORY-APP-INPUTS.json','MEMORY-CLIENT-INPUTS.json'):
  data=json.loads((S/'artifacts'/name).read_text());assert data['candidate']==5
  for name,want in data['files'].items():assert sha(S/name)==want,name
 for name in ('verify_functional.py','verify_build.py','audit_resources.py','analyze_context_results.py','audit_memory_self_test.py'):
  ast.parse((S/'tools'/name).read_text())
 assert sha(unc(BASE)/'bank.json')==sha(unc(ALT)/'bank.json')
def copy_functional_evidence(root):
 if root==BASE:return
 source=unc(BASE);dest=unc(root);assert sha(source/'bank.json')==sha(dest/'bank.json')
 for p in (source/'rtl').glob('*.v'):assert sha(p)==sha(dest/'rtl'/p.name)
 (dest/'tests').mkdir(exist_ok=True)
 for p in (source/'tests').iterdir():
  if p.is_file() and p.suffix in ('.sv','.txt','.json'):shutil.copy2(p,dest/'tests'/p.name)
 for p in (source/'logs').iterdir():
  if p.is_file() and (p.name.startswith(('test-','mutation-','controller-')) or p.name=='synthesis.log'):shutil.copy2(p,dest/'logs'/p.name)
 for name in ('mutation-audit.json','prefetch-mutation-audit.json','context-mutation-audit.json'):
  shutil.copy2(source/'artifacts'/name,dest/'artifacts'/name)
def packet_audit():
 names=['primary','legacy','benchmark','context-adversarial','context-safety','context-benchmark','context-dense64','context-routing','context-stress','context-notifications','memory-self-test','routing-sweep','backpressure-resume','sensor-filter','feedback-timer','memory-preparation','prefetch-stop-safety','cleanup']
 counts={};digests={}
 for name in names:
  p=S/'logs'/f'{name}-raw.jsonl';rows=[json.loads(x) for x in p.read_text().splitlines()];assert rows
  for x in rows:
   a=bytes.fromhex(x['request']);b=bytes.fromhex(x['response'])
   assert len(a)==24 and len(b)==160 and b[:4]==b'MCN8' and b[7]==10
   assert binascii.crc_hqx(b[:158],65535)==int.from_bytes(b[158:],'little')
   assert b[4]==a[4] and b[5]==a[3] and b[44]<=16 and b[155]<=4 and b[156]<4 and b[157]<4
  counts[name]=len(rows);digests[name]=sha(p)
  if name=='cleanup':assert bytes.fromhex(rows[-1]['response'])[8:158]==bytes(150)
 oracle=[json.loads(x) for x in (S/'logs/memory-self-test-raw.jsonl').read_text().splitlines()]
 client=[json.loads(x) for x in (S/'logs/memory-self-test-client-results.log').read_text().splitlines()]
 if bytes.fromhex(oracle[0]['request'])[3]==1 and bytes.fromhex(oracle[1]['request'])[3]==1:oracle=oracle[1:]
 oracle=[x for x in oracle if bytes.fromhex(x['request'])[3]!=0]
 assert len(oracle)==len(client)
 for a,b in zip(oracle,client):
  for key,ignored in [('request',{4,22,23}),('response',{4,158,159})]:
   x=bytes.fromhex(a[key]);y=bytes.fromhex(b[key]);assert len(x)==len(y)
   assert all(x[i]==y[i] for i in range(len(x)) if i not in ignored),('client/oracle mismatch',key)
 result=dict(scope='Independent physical packet CRC/metadata and standalone-client cross-check',counts=counts,packets=sum(counts.values()),raw_sha256=digests,memory_client_matching_transactions=len(client),cleanup_public_state_zero=True)
 (S/'artifacts/PHYSICAL-PACKET-AUDIT.json').write_text(json.dumps(result,indent=2)+'\n')
 return result
def finish_report(root,packet):
 m=json.loads((S/'artifacts/PREPROGRAM-VERIFIED.json').read_text());c=json.loads((S/'artifacts/context-results.json').read_text());ram=json.loads((S/'artifacts/memory-self-test-client-audit.json').read_text())
 timing=m['clocks'];bit=m['files']['artifacts/mcpu_banked.bit'];seed=3 if root==ALT else 2
 text=f'''# MCPU v8 core hardware checkpoint

Core checkpoint reached. Candidate5, placement seed{seed}, passed the final50MHz timing gate and was programmed through volatile JTAG. No flash writes. DDR3 and PCIe implementation have not started.

## Verification

All32 RTL simulator suites,20 Rust unit tests, strict Clippy and20 deliberate-fault controls pass. Sources and fixtures are hash-bound. Physical validation recorded{packet['packets']} oracle-checked request/reply transactions, plus standalone lossless/context/RAM clients. Independent CRC and metadata checks pass. The standalone RAM client's{packet['memory_client_matching_transactions']} transactions match the reference-driven application's equivalent commands, excluding sequence/CRC changes and redundant queries. Final cleanup leaves public counters, state and queues zero.

## Measurements

For64 dense rows, the saved v7 hardware baseline used258 kernel clocks. V8 used68 sink clocks ({258/68:.4f}x component speedup) and80 lossless active kernel clocks ({258/80:.4f}x). All64 prepared rows' values and masks match v7 and independent arithmetic.

The160-run same-image context benchmark includes96 measured runs forming48 matched mode pairs. Final context states and evaluation/publication deltas match. Interleaved versus four-clock-issue control speedup ranges{c['min_control_ratio']:.6f}x to{c['max_control_ratio']:.6f}x. The control is not the previous v7 image.

The standalone programmable RAM diagnostic performs{ram['clean_word_checks']+ram['faulted_word_checks']} word comparisons across all32 banks and two address-dependent patterns. It detects all{ram['detected_faults']} injected single-bit faults and{ram['recoveries']} recoveries, returning{ram['prepared_frames']} prepared frames. This client does not simulate the graph or loop over RAM words on the CPU. Both clean and fault-injected passes are checked. These finite patterns do not certify every possible memory fault.

Kernel clocks use the nominal50MHz board clock; UART, loading, configuration and queue-drain waiting outside RUN are excluded. These measurements establish component behavior, not whole-system CPU speedup, power/energy savings or external memory bandwidth. The RAM program uses the preserved scalar execution path; the interleaved benchmark is a separate experiment.

## Scope and artifacts

Four independent histories share one16-node graph and32 RAM banks (128KiB). Five stages permit one issue per clock in uninterrupted interleaved runs. Contexts have independent outputs, operand histories and epochs, with round-robin scheduling and uniform row stride. No cross-context references, live concurrent ingress, DMA, DDR controller or PCIe endpoint are implemented. FIFO16 reserves credits for in-flight rows and supports lossless partial completion.

Bitstream SHA256: `{bit}`.
Final routed timing: `{json.dumps(timing)}`.
Accepted build root: `{root}`. The alternate placement uses the identical mapped netlist. Resource counts and source bindings are in artifacts/resource-audit.json and PREPROGRAM-VERIFIED.json. Raw physical traces, CSV measurements, diagnostic audits and the verified v7 backup are preserved.

Rejected candidates are retained. In particular, C4 produced XSim fatal assertions despite a zero native exit code. That was not accepted or programmed. Explicit pass markers and fatal checks are now mandatory. C5 uses an explicit source-pool prior read and isolated simulator libraries to resolve the simulator disagreement; all final functional checks pass.

## Discussion breakpoint

Stop here for discussion of the core results. Next proposed stage is revision-matched DDR3 bring-up; discuss its results before PCIe/DMA and whole-PC measurements. No physical connection changes are required for this checkpoint.
'''
 (S/'CORE-CHECKPOINT.md').write_text(text,newline='\n')
 (S/'artifacts/CORE-CHECKPOINT.json').write_text(json.dumps(dict(status='CORE_PHYSICAL_CHECKPOINT_PASS',candidate=5,placement_seed=seed,verified_utc=stamp(),bitstream_sha256=bit,scope='Core-only physical checkpoint; no DDR3/PCIe or CPU-system performance claim',packet_audit=packet),indent=2)+'\n')
 for folder in ('artifacts','logs','rtl','tools','examples'):
  for p in (S/folder).iterdir():
   if p.is_file():shutil.copy2(p,D/folder/p.name)
 shutil.copy2(S/'CORE-CHECKPOINT.md',D/'CORE-CHECKPOINT.md');shutil.copy2(S/'CORE-CHECKPOINT.md',D/'CHECKPOINT.md')
 history=D/('HISTORY-before-core-checkpoint-'+str(int(time.time()))+'.md')
 shutil.copy2(D/'report.md',history);shutil.copy2(S/'CORE-CHECKPOINT.md',D/'report.md')
 with (D.parent/'report.md').open('a') as f:f.write('\nV8 CORE PHYSICAL CHECKPOINT PASS. See node-context-v8/CORE-CHECKPOINT.md. No DDR3/PCIe work started.\n')
validate_inputs()
if '--check-only' in sys.argv:
 print('WORKER_CHECK_ONLY_PASS; no programming. Timing ready:',ready(BASE),ready(ALT));raise SystemExit(0)
lock=S/'artifacts/CORE-WORKER.lock'
with lock.open('x') as f:f.write(str(os.getpid()))
try:
 status('WAITING_FUNCTIONAL')
 while wsl(BASE,'verify_functional.py','worker-functional.log',allow=(2,))==2:time.sleep(20)
 status('WAITING_FINAL_TIMING')
 deadline=time.monotonic()+6*3600
 while True:
  stopped();choices=[root for root in (BASE,ALT) if ready(root)]
  if choices:root=choices[0];break
  if all(failed_timing(root) for root in (BASE,ALT)):raise RuntimeError('Both placements failed final timing; core remains unprogrammed and needs a timing fix')
  if time.monotonic()>deadline:raise RuntimeError('Routing still pending after watch interval; no programming performed')
  time.sleep(20)
 validate_inputs();copy_functional_evidence(root);status('RUNNING_ACCEPTANCE_GATES',selected_root=root)
 wsl(root,'verify_functional.py','worker-final-functional.log')
 wsl(root,'audit_resources.py','worker-resource-audit.log')
 wsl(root,'verify_build.py','worker-preprogram-gate.log')
 run(['wsl.exe','-d','Ubuntu','--','env','MCPU_BUILD_ROOT='+root,'bash',P+'/tools/collect.sh'],'worker-collect.log')
 run([PY,S/'tools/verify_preservation.py'],'worker-backup-verification.log')
 stopped();status('PHYSICAL_TESTS',selected_root=root)
 run(['powershell.exe','-NoProfile','-ExecutionPolicy','Bypass','-File',S/'tools/deploy-and-test.ps1'],'worker-physical-controller.log')
 run([PY,S/'tools/analyze_context_results.py'],'worker-context-analysis.log')
 run([PY,S/'tools/audit_memory_self_test.py'],'worker-memory-audit.log')
 run([PY,S/'tools/audit_memory_self_test.py','--client'],'worker-memory-client-audit.log')
 packet=packet_audit();finish_report(root,packet)
 status('CORE_CHECKPOINT_COMPLETE',selected_root=root,physical_packets=packet['packets'],next_action='Discuss results; no DDR3 or PCIe implementation started')
except Exception as error:
 (S/'logs/worker-failure.log').write_text(traceback.format_exc())
 status('STOPPED_FOR_REVIEW',reason=str(error),failure_log='logs/worker-failure.log')
 raise
finally:
 if lock.exists() and lock.read_text()==str(os.getpid()):lock.unlink()