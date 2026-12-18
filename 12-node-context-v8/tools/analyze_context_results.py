"""Independent CRC, matched-run, and saved-v7 trace audit. Requires physical raw logs."""
from pathlib import Path
import json,csv,hashlib
r=Path(__file__).resolve().parents[1]
def u(b,o,n):return int.from_bytes(b[o:o+n],'little')
def crc(data):
 c=65535
 for b in data:
  c^=b<<8
  for _ in range(8):c=((c<<1)^ (0x1021 if c&32768 else 0))&65535
 return c
def load(name,version=10):
 p=r/'logs'/name;rows=[]
 for line in p.read_text().splitlines():
  v=json.loads(line);a=bytes.fromhex(v['request']);b=bytes.fromhex(v['response'])
  assert len(a)==24 and len(b)==160
  assert b[:4]==(b'MCN8' if version==10 else b'MCN6') and b[7]==version
  assert crc(b[:158])==u(b,158,2) and b[4]==a[4] and b[5]==a[3]
  rows.append((a,b))
 return rows
rows=load('context-benchmark-raw.jsonl')
index=json.loads((r/'tests/context-benchmark-index.json').read_text())
runs=[(i,a,b) for i,(a,b) in enumerate(rows) if a[3] in (10,11)]
assert len(rows)==6996 and len(runs)==len(index)==160
measured=[];paired={}
for (i,a,b),desc in zip(runs,index):
 assert a[3]==desc['op'] and a[5]==desc['flags']
 assert (u(a,6,2),u(a,8,2),u(a,10,2),a[12])==(desc['count'],desc['step'],desc['offset'],desc['context'])
 before=rows[i-1][1];delta={name:u(b,o,n)-u(before,o,n) for name,o,n in [('ticks',16,8),('evaluations',24,8),('suppressed',32,8),('published',40,4),('cycles',123,8)]}
 assert b[6]==0 and b[44]==0 and u(b,139,2)==0
 assert delta['ticks']==desc['count']
 assert delta['cycles']==(desc['count']+4 if a[3]==10 else 4*desc['count']+1)
 if desc['warmup']:continue
 states=[]
 for j,(req,reply) in enumerate(rows[i+1:i+69]):
  context=j//17;node=j%17-1
  assert req[3]==(13 if node==-1 else 12) and req[6]==context
  if node>=0:assert req[7]==node
  assert reply[6]==0 and reply[157]==context
  states.append(u(reply,119,4))
 assert len(states)==68
 key=(desc['name'],desc['count'],desc['repeat']);mode=desc['op']
 paired.setdefault(key,{})[mode]=(delta,states)
 measured.append(dict(name=desc['name'],count=desc['count'],repeat=desc['repeat'],op=mode,**delta))
assert len(measured)==96 and len(paired)==48
ratios=[]
for key,modes in paired.items():
 assert set(modes)=={10,11}
 fast,slow=modes[10],modes[11]
 assert fast[1]==slow[1],('context state mismatch',key)
 assert all(fast[0][k]==slow[0][k] for k in ('ticks','evaluations','suppressed','published'))
 ratios.append(slow[0]['cycles']/fast[0]['cycles'])
old=load('v7-dense64-baseline-raw.jsonl',9)
new=load('context-dense64-raw.jsonl')
def frames(rows):
 return [(u(b,45,2),[u(b,55+4*k,4) for k in range(16)]) for a,b in rows if a[3]==8 and b[6]==0]
assert len(frames(old))==len(frames(new))==64 and frames(old)==frames(new)
for row,(mask,values) in enumerate(frames(new)):
 assert mask==65535
 word=(17+row*37)&65535
 assert values==[(word^((2*k*1237)&65535))+(word^(((2*k+1)*1237)&65535)) for k in range(16)]
def kernels(rows,ops):
 return [u(b,123,8)-u(rows[i-1][1],123,8) for i,(a,b) in enumerate(rows) if a[3] in ops]
assert kernels(old,{7})==[258,66,64,64,64]
assert kernels(new,{10})==[68,20,20,20,20]
result=dict(scope='Physical RAM-resident component kernels; setup/UART excluded; not system speedup or energy',benchmark_packets=len(rows),runs=160,measured_runs=96,matched_pairs=48,min_control_ratio=min(ratios),max_control_ratio=max(ratios),v7_dense64_cycles=258,v8_dense64_sink_cycles=68,v8_dense64_lossless_cycles=80,dense64_frames_checked=64,measurements=measured)
(r/'artifacts/context-results.json').write_text(json.dumps(result,indent=2)+'\n')
with (r/'artifacts/context-measurements.csv').open('w',newline='') as f:
 writer=csv.DictWriter(f,fieldnames=list(measured[0]));writer.writeheader();writer.writerows(measured)
print('ALL_CONTEXT_PHYSICAL_ANALYSIS_PASS',json.dumps({k:v for k,v in result.items() if k!='measurements'}))