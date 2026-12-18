"""Revalidate saved physical packets and compare v7 against actual v6 hardware."""
from pathlib import Path
import binascii,json,re,statistics,csv
R=Path(__file__).resolve().parents[1];V=R.parent/'node-speed-v6'
def read(path):
 b=path.read_bytes();return b.decode('utf-16'if b.startswith(b'\xff\xfe')else'utf-8')
def rows(path):
 out=[]
 for line in read(path).splitlines():
  x=json.loads(line);p=bytes.fromhex(x['request']);q=bytes.fromhex(x['response'])
  assert len(p)==24 and len(q)==160 and q[:4]==b'MCN6' and q[7]==9
  assert q[4:6]==bytes([p[4],p[3]]) and q[6]<=6 and q[44]<=16
  assert binascii.crc_hqx(q[:158],65535)==int.from_bytes(q[158:],'little')
  out.append((p,q))
 return out
def u(q,o,n):return int.from_bytes(q[o:o+n],'little')
def functional(q):return q[:123]+q[131:151]+q[155:158]
def pair(a,b):
 assert len(a)==len(b),(len(a),len(b))
 for i,((p,q),(pp,qq))in enumerate(zip(a,b)):
  assert p==pp and functional(q)==functional(qq),('functional pair',i)
def runs(rr):
 out=[];prev=None
 for i,(p,q)in enumerate(rr):
  if p[3]==7 and q[6]in(0,5):
   assert prev is not None
   dt=u(q,16,8)-u(prev,16,8);dc=u(q,123,8)-u(prev,123,8);ds=u(q,151,4)-u(prev,151,4);db=u(q,143,8)-u(prev,143,8)
   omitted_alu=6*dt-2*ds-(4*db-1 if db else 0)-dc
   assert 0<=omitted_alu<=dt-db,(i,dt,dc,ds,db,omitted_alu)
   if p[5]&16:assert dc==dt*6 and ds==db==0
   out.append(dict(command=i,logical_ticks=dt,cycles=dc,flags=p[5],step=u(p,8,2),status=q[6],source_skips=ds,bulk_ticks=db))
  prev=q
 return out
names=['physical-hardware-raw.jsonl','physical-legacy-hardware-raw.jsonl','benchmark-raw.jsonl']
summary={};recorded=0
for name in names:
 a=rows(R/'logs'/name);b=rows(V/'logs'/name);pair(a,b);rr=runs(a)
 summary[name]=dict(requests=len(a),logical_ticks=sum(x['logical_ticks']for x in rr),kernel_clocks=sum(x['cycles']for x in rr))
 recorded+=len(a)
 if 'legacy' in name:assert a==b
for path in sorted((R/'logs').glob('example-*-raw.jsonl')):
 a=rows(path);other=V/'logs'/path.name
 if other.exists():pair(a,rows(other))
 elif path.name in ['example-prefetch-memory-raw.jsonl','example-prefetch-stress-raw.jsonl','example-prefetch-stop-safety-raw.jsonl']:pair(a,rows(R/'logs'/path.name.replace('example-','v6-')))
 else:raise AssertionError(path)
 rr=runs(a);summary[path.name]=dict(requests=len(a),logical_ticks=sum(x['logical_ticks']for x in rr),kernel_clocks=sum(x['cycles']for x in rr),popped_frames=sum(p[3]==8 and q[6]==0 for p,q in a));recorded+=len(a)
# Matched benchmark metadata selects three measured runs, excluding the two warm jobs.
markers=[json.loads(x)for x in re.findall(r'BENCH_RUN (\{[^\r\n]+\})',read(R/'logs/benchmark-physical.log'))]
a=rows(R/'logs/benchmark-raw.jsonl');b=rows(V/'logs/benchmark-raw.jsonl');ar={x['command']:x for x in runs(a)};br={x['command']:x for x in runs(b)}
cases=[]
for key in dict.fromkeys((x['name'],x['ticks'])for x in markers):
 chosen=[x for x in markers if(x['name'],x['ticks'])==key and not x['legacy']];assert len(chosen)==3
 ac=[ar[x['command']]['cycles']for x in chosen];bc=[br[x['command']]['cycles']for x in chosen];assert len(set(ac))==len(set(bc))==1
 cases.append(dict(name=key[0],ticks=key[1],v6_cycles=bc[0],v7_cycles=ac[0],speedup=bc[0]/ac[0],v6_kernel_ns=bc[0]*20,v7_kernel_ns=ac[0]*20))
assert len(cases)==19 and all(x['v7_cycles']<=x['v6_cycles']for x in cases)
# The new dense memory application is compared against a separately recorded v6 board run.
a=rows(R/'logs/example-prefetch-memory-raw.jsonl');b=rows(R/'logs/v6-prefetch-memory-raw.jsonl');aa=runs(a);bb=runs(b)
assert len(aa)==len(bb)==18
prefetch=[dict(**x,v6_cycles=y['cycles'],speedup=y['cycles']/x['cycles'])for x,y in zip(aa,bb)]
assert prefetch[0]['cycles']==258 and prefetch[0]['v6_cycles']==384
# Client uses arithmetic expectations, not Model.apply; every returned frame is checked again here.
lines=read(R/'logs/client-lossless-frames.jsonl').splitlines();frames=[json.loads(x)for x in lines if x.startswith('{')];assert len(frames)==100
for i,x in enumerate(frames,1):
 q=bytes.fromhex(x['reply']);mask=u(q,45,2);assert mask==3 and u(q,47,4)==i and u(q,51,4)==1
 row=(i-1)*17;value=((row*37)&65535)^0xa55a;assert u(q,55,4)==value and u(q,59,4)==i%32
 assert binascii.crc_hqx(q[:158],65535)==u(q,158,2)
assert 'CLIENT_LOSSLESS_PASS' in lines[-1]
assert u(bytes.fromhex(frames[-1]['reply']),123,8)==402
cleanup=rows(R/'logs/cleanup-raw.jsonl');assert len(cleanup)==2 and cleanup[-1][1][8:158]==bytes(150);recorded+=2
out=dict(status='PHYSICAL_RESULTS_PASS',v7_recorded_request_pairs=recorded,new_v6_baseline_requests=sum(len(rows(R/'logs'/name))for name in ['v6-prefetch-memory-raw.jsonl','v6-prefetch-stress-raw.jsonl','v6-prefetch-stop-safety-raw.jsonl']),cases=cases,dense_memory_runs=prefetch,client_exact_frames=100,campaigns=summary,scope='Kernel clocks at nominal 50MHz; no UART/setup/CPU-system/power/external-memory speed claim')
(R/'artifacts/results.json').write_text(json.dumps(out,indent=2)+'\n')
with(R/'artifacts/comparisons.csv').open('w',newline='')as f:
 w=csv.DictWriter(f,fieldnames=list(cases[0]));w.writeheader();w.writerows(cases)
print(json.dumps({k:v for k,v in out.items()if k not in ['cases','dense_memory_runs','campaigns']},indent=2))
for x in cases:print(x['name'],x['ticks'],x['v6_cycles'],x['v7_cycles'],round(x['speedup'],5))
print('DENSE_MEMORY',prefetch[0]);print('ALL_SAVED_RESULTS_VERIFIED')
