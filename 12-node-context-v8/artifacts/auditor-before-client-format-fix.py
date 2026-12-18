"""Independent saved-packet audits after bounded physical campaigns."""
from pathlib import Path
import json,time,subprocess,sys,hashlib,binascii,datetime,shutil,traceback
S=Path(__file__).resolve().parent;C=Path(r'\\<NAS>\share\FPGA\node-context-v8\candidate11')
def save(result):
 result['utc']=datetime.datetime.now(datetime.timezone.utc).isoformat()
 for root in [S,C]:(root/'artifacts/POST-CAMPAIGN-AUDIT.json').write_text(json.dumps(result,indent=2)+'\n')
try:
 deadline=time.monotonic()+10800
 while True:
  state=json.loads((S/'artifacts/CONTINUATION.json').read_text());phase=state['phase']
  if phase=='PHYSICAL_CAMPAIGNS_PASSED_TRACE_AUDIT_PENDING':break
  if phase in ['TIMING_REJECTED_NO_PROGRAMMING','GATE_STOP_NO_PROGRAMMING','REJECTED_V7_RESTORED','RESTORATION_REQUIRES_REVIEW']:
   save(dict(phase='NOT_RUN_PHYSICAL_CAMPAIGNS_INCOMPLETE',controller=phase));raise SystemExit(0)
  if time.monotonic()>deadline:raise RuntimeError('Audit monitor watchdog')
  time.sleep(20)
 names='counter-transition-smoke primary legacy benchmark context-adversarial context-safety context-benchmark context-dense64 context-routing context-stress context-notifications memory-self-test routing-sweep backpressure-resume sensor-filter feedback-timer memory-preparation prefetch-stop-safety cleanup'.split()
 paths=[S/'logs'/f'{n}-raw.jsonl' for n in names]+[S/'logs'/f'{n}-client-results.log' for n in ['lossless','contexts','memory-self-test']]
 counts={};digests={}
 for p in paths:
  count=0
  for line in p.read_text().splitlines():
   v=json.loads(line);a=bytes.fromhex(v['request']);b=bytes.fromhex(v['response']);assert len(a)==24 and len(b)==160
   assert b[:4]==b'MCN8' and b[7]==10 and a[3]==b[5] and a[4]==b[4]
   assert binascii.crc_hqx(b[:158],65535)==int.from_bytes(b[158:160],'little')
   count+=1
  assert count>0;counts[p.name]=count;digests[p.name]=hashlib.sha256(p.read_bytes()).hexdigest()
 for script,args in [('analyze_context_results.py',[]),('audit_memory_self_test.py',[]),('audit_memory_self_test.py',['--client'])]:
  name=script.replace('.py','')+('-client' if args else '')
  with (S/'logs'/('post-'+name+'.log')).open('w') as f:
   subprocess.run([sys.executable,str(S/'tools'/script),*args],cwd=S,stdout=f,stderr=subprocess.STDOUT,check=True,timeout=300)
 save(dict(phase='FINITE_PHYSICAL_TRACE_AUDITS_PASS',scope='Finite on-chip campaigns plus matched component-kernel/RAM audits; not whole-system speedup, energy, DDR, PCIe, or exhaustive correctness',packet_counts=counts,total_packets=sum(counts.values()),raw_sha256=digests,bitstream_sha256=hashlib.sha256((S/'artifacts/mcpu_banked.bit').read_bytes()).hexdigest()))
 for sub in ['artifacts','logs']:
  for f in (S/sub).glob('*'):
   if f.is_file():shutil.copy2(f,C/sub/f.name)
 print('FINITE_PHYSICAL_TRACE_AUDITS_PASS',sum(counts.values()),flush=True)
except SystemExit:raise
except BaseException:
 save(dict(phase='AUDIT_FAILED_NO_ACCEPTANCE',error=traceback.format_exc()));raise
