"""Offline independent packet/counter/queue and matched-control audit. No live device access."""
from pathlib import Path
import binascii,csv,hashlib,json
R=Path(__file__).resolve().parents[1]
def get(b,o,n):return int.from_bytes(b[o:o+n],'little')
def load(p):return [json.loads(s) for s in p.read_text(encoding='utf-8-sig').splitlines() if s.startswith('{')]
def default_node():return [1,48,48,0,0xffffffff,0]
def decode(path):
 records=load(path);previous=None;nodes=[default_node() for _ in range(16)];shadow=[n.copy() for n in nodes];windows=[0]*32;sw=windows.copy();memory=bytearray(131072);runs=[];last_run=None;rejected=0;pops=0;last_pop_epoch=0;total_ticks=0;evals=0;published=0;full_stops=0;opset=set()
 for index,item in enumerate(records):
  p=bytes.fromhex(item['request']);q=bytes.fromhex(item['response']);assert len(p)==24 and len(q)==160
  assert q[:4]==b'MCN5' and q[7]==8 and q[4:6]==bytes([p[4],p[3]])
  assert binascii.crc_hqx(q[:158],65535)==get(q,158,2)
  assert not any(q[143:158]) and q[44]<=16
  status=q[6];op=p[3];a=p[6:22]
  if status in [1,2]:
   assert previous is not None and q[7:158]==previous[7:158];rejected+=1
  else:
   assert p[2]==8 and binascii.crc_hqx(p[2:22],65535)==get(p,22,2)
   if op==1:
    nodes=[default_node() for _ in range(16)];shadow=[n.copy() for n in nodes];windows=[0]*32;sw=windows.copy();memory=bytearray(131072);last_run=None;last_pop_epoch=0
    assert all(get(q,o,n)==0 for o,n in [(8,4),(12,4),(16,8),(24,8),(32,8),(40,4),(44,1),(45,2),(47,4),(51,4),(119,4),(123,8),(131,4),(135,4),(139,2)])
   if op==2:shadow[a[0]]=[a[1],a[2],a[3],a[4],get(a,5,4),get(a,9,4)]
   if op==3:sw[a[0]]=get(a,1,2)
   if op==4:nodes=[n.copy() for n in shadow];windows=sw.copy()
   if op==5:
    at=2*(a[0]*2048+get(a,1,2));memory[at:at+2]=a[3:5]
   if op==6:assert get(q,119,4)==get(memory,2*(a[0]*2048+get(a,1,2)),2)
   if op==7:
    assert previous is not None
    dt=get(q,16,8)-get(previous,16,8);de=get(q,24,8)-get(previous,24,8);ds=get(q,32,8)-get(previous,32,8);dp=get(q,40,4)-get(previous,40,4);enabled=sum(bool(n[3]&1) for n in nodes)
    assert get(q,123,8)-get(previous,123,8)==6*dt
    assert get(q,8,4)==(get(previous,8,4)+dt)&0xffffffff
    assert 0<=dp<=dt and 0<=ds<=enabled*dt and 0<=de<=enabled*dt
    if p[5]&1:assert de==enabled*dt
    else:assert de+ds==enabled*dt
    assert q[44]==previous[44]+(0 if p[5]&2 else dp)
    requested=get(a,0,2);assert dt<=requested
    if dt:
     assert get(q,139,2)==requested-dt
     assert get(q,141,2)==(get(a,9,2)+dt*get(a,2,2))&2047
    if status==0:assert dt==requested
    if status==5:full_stops+=1;assert q[44]==16 and dt<requested
    profile=hashlib.sha256(json.dumps([nodes,windows,hashlib.sha256(memory).hexdigest(),get(previous,8,4),get(previous,12,4),requested,get(a,2,2),get(a,4,4),a[8],get(a,9,2),p[5]&~1]).encode()).hexdigest()
    run=dict(command=index,flags=p[5],requested=requested,ticks=dt,evals=de,suppressed=ds,published=dp,cycles=6*dt,profile=profile,status=status,outputs={},queue_before=previous[44],queue_after=q[44],active_banks=get(q,135,4).bit_count())
    runs.append(run);last_run=run;total_ticks+=dt;evals+=de;published+=dp
    opset.update(n[0] for n in nodes if n[3]&1)
   if op==8:
    if status==0:
     assert previous[44]>0 and q[44]==previous[44]-1
     ep=get(q,47,4);assert ep>last_pop_epoch and ep<=get(q,8,4);last_pop_epoch=ep
     assert get(q,45,2)!=0 and get(q,51,4)<=get(q,12,4);pops+=1
    else:assert status==6 and previous[44]==0 and q[7:158]==previous[7:158]
   if op==9 and last_run is not None:last_run['outputs'][str(a[0])]=get(q,119,4)
  active=0
  for opn,sa,sb,f,mask,imm in nodes:
   if f&1:
    if sa<32:active|=1<<sa
    if opn not in [1,11,12,15] and sb<32:active|=1<<sb
  assert get(q,135,4)==active
  previous=q
 return dict(requests=len(records),runs=runs,ticks=total_ticks,evaluations=evals,published_frames=published,popped_frames=pops,rejected_state_preserved=rejected,full_queue_stops=full_stops,operations_exercised=sorted(opset))
def main():
 main=decode(R/'logs/physical-raw.jsonl');assert main['requests']==1598 and main['operations_exercised']==list(range(1,16))
 groups={}
 for run in main['runs']:
  if run['flags']&2 and run['ticks']>=64 and len(run['outputs'])==16:groups.setdefault(run['profile'],{})[run['flags']&1]=run
 pairs=[]
 for g in groups.values():
  if 0 not in g or 1 not in g:continue
  a,b=g[0],g[1];assert a['outputs']==b['outputs'] and a['published']==b['published'] and a['cycles']==b['cycles'] and a['suppressed']==b['suppressed']
  pairs.append(dict(flags=a['flags'],ticks=a['ticks'],filtered_evaluations=a['evals'],full_evaluations=b['evals'],evaluation_ratio=b['evals']/a['evals'],same_cycles=a['cycles'],published_frames=a['published']))
 assert len(pairs)==3
 examples={p.stem:decode(p) for p in sorted((R/'logs').glob('example-*-raw.jsonl'))}
 assert len(examples)==6
 frames=load(R/'logs/client-lossless-frames.jsonl');assert len(frames)==100
 for ep,item in enumerate(frames,1):
  q=bytes.fromhex(item['reply']);assert len(q)==160 and q[:4]==b'MCN5' and binascii.crc_hqx(q[:158],65535)==get(q,158,2)
  assert get(q,47,4)==ep and get(q,51,4)==1 and get(q,45,2)==3
  assert get(q,55,4)==((((ep-1)*17)*37)^0xa55a)&65535 and get(q,59,4)==ep%32
 assert 'CLIENT_LOSSLESS_PASS frames=100 ticks=100 queue_stops=6 cursor=1700' in (R/'logs/client-lossless-frames.jsonl').read_text()
 main.update(client_lossless_frames=100,control_pairs=pairs,examples=examples,bitstream_sha256=hashlib.sha256((R/'artifacts/mcpu_banked.bit').read_bytes()).hexdigest())
 (R/'artifacts/results.json').write_text(json.dumps(main,indent=2)+'\n')
 with (R/'artifacts/control-comparisons.csv').open('w',newline='') as f:
  w=csv.DictWriter(f,fieldnames=pairs[0]);w.writeheader();w.writerows(pairs)
 print(json.dumps({k:v for k,v in main.items() if k not in ['runs','examples']},indent=2));print('EXAMPLES',[(k,v['requests'],v['ticks']) for k,v in examples.items()])
if __name__=='__main__':main()