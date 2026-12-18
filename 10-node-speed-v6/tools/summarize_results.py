"""Independent audit of recorded v6 timings and v5/CPU matched results; no device access."""
from pathlib import Path
import binascii,csv,hashlib,json,statistics
R=Path(__file__).resolve().parents[1]
def text(p):
 b=p.read_bytes();return b.decode('utf-16'if b.startswith(b'\xff\xfe')else'utf-8-sig')
def load(p):return [json.loads(s)for s in text(p).splitlines()if s.startswith('{')]
def n(q,o,w):return int.from_bytes(q[o:o+w],'little')
def default():return [1,48,48,0,0xffffffff,0]
def packets(path,version=9):
 rows=load(path);previous=None;nodes=[default()for _ in range(16)];shadow=[x.copy()for x in nodes];runs={};pops=[];rejects=0;logical=0
 for idx,item in enumerate(rows):
  p=bytes.fromhex(item['request']);q=bytes.fromhex(item['response']);assert len(p)==24 and len(q)==160 and q[:4]==(b'MCN6'if version==9 else b'MCN5')and q[7]==version
  assert binascii.crc_hqx(q[:158],65535)==n(q,158,2)and q[4:6]==bytes([p[4],p[3]])and q[44]<=16 and not any(q[155:158])
  status=q[6];op=p[3];a=p[6:22]
  if status in [1,2]:assert previous is not None and q[7:158]==previous[7:158];rejects+=1
  else:
   assert p[2]==version and binascii.crc_hqx(p[2:22],65535)==n(p,22,2)
   if op==1:nodes=[default()for _ in range(16)];shadow=[x.copy()for x in nodes];assert not any(q[8:158])
   if op==2:shadow[a[0]]=[a[1],a[2],a[3],a[4],n(a,5,4),n(a,9,4)]
   if op==4:nodes=[x.copy()for x in shadow]
   if op==7:
    assert previous is not None;dt=n(q,16,8)-n(previous,16,8);dc=n(q,123,8)-n(previous,123,8);de=n(q,24,8)-n(previous,24,8);ds=n(q,32,8)-n(previous,32,8);dp=n(q,40,4)-n(previous,40,4);bulk=n(q,143,8)-n(previous,143,8)if version==9 else 0;reuse=n(q,151,4)-n(previous,151,4)if version==9 else 0
    enabled=sum(bool(x[3]&1)for x in nodes);requested=n(a,0,2);assert 0<=dt<=requested and 0<=bulk<=dt and 0<=reuse<=dt and 0<=dp<=dt
    assert n(q,8,4)==(n(previous,8,4)+dt)&0xffffffff
    assert q[44]==previous[44]+(0 if p[5]&2 else dp)
    if dt:assert n(q,139,2)==requested-dt and n(q,141,2)==(n(a,9,2)+dt*n(a,2,2))&2047
    if status==0:assert dt==requested
    else:assert status==5 and q[44]==16 and dt<requested
    if p[5]&1:assert de==enabled*dt
    else:assert de+ds==enabled*dt
    legacy=version==8 or bool(p[5]&16)
    if legacy:assert dc==6*dt and bulk==reuse==0
    else:
     bypass=6*dt-2*reuse-(4*bulk-1 if bulk else 0)-dc
     assert 0<=bypass<=dt-bulk,(idx,dt,dc,bulk,reuse,bypass)
     if bulk:
      assert p[5]&29==0 and n(a,2,2)==0
      assert not any(f&1 and(f&4 or sa==49 or(opn not in[1,11,12,15]and sb==49))for opn,sa,sb,f,mask,imm in nodes)
    runs[idx]=dict(ticks=dt,cycles=dc,bulk_ticks=bulk,source_skips=reuse,evals=de,suppressed=ds,published=dp,flags=p[5],post=q.hex())
    logical+=dt
   if op==8 and status==0:
    assert previous[44]>0 and q[44]==previous[44]-1 and n(q,45,2)!=0
    pops.append(dict(epoch=n(q,47,4),generation=n(q,51,4),mask=n(q,45,2),values=[n(q,55+4*i,4)for i in range(16)]))
   if op==8 and status==6:assert previous[44]==0 and q[7:158]==previous[7:158]
  active=0
  for opn,sa,sb,f,mask,imm in nodes:
   if f&1:
    if sa<32:active|=1<<sa
    if opn not in[1,11,12,15]and sb<32:active|=1<<sb
  assert n(q,135,4)==active
  item['p']=p;item['q']=q;previous=q
 return rows,runs,pops,dict(requests=len(rows),logical_ticks=logical,tick_commands=len(runs),rejected_state_preserved=rejects,popped_frames=len(pops))
def same_useful(a,b):assert a[6]==b[6]and a[8:123]==b[8:123]and a[131:143]==b[131:143]
def main():
 fast,fr,fp,fs=packets(R/'logs/physical-hardware-raw.jsonl');slow,sr,sp,ss=packets(R/'logs/physical-legacy-hardware-raw.jsonl');assert len(fast)==len(slow)==1599
 for a,b in zip(fast,slow):same_useful(a['q'],b['q']);assert a['p'][3]==b['p'][3]and a['p'][6:22]==b['p'][6:22]
 bench,runs,_,bs=packets(R/'logs/benchmark-raw.jsonl');assert len(bench)==6028
 markers=[json.loads(x[len('BENCH_RUN '):])for x in text(R/'logs/benchmark-physical.log').splitlines()if x.startswith('BENCH_RUN ')];assert len(markers)==114
 groups={}
 for m in markers:
  r=runs[m['command']];assert r['ticks']==m['ticks']and bool(r['flags']&16)==m['legacy'];values=[]
  for i in range(16):
   item=bench[m['command']+1+i];assert item['p'][3]==9 and item['p'][6]==i;values.append(n(item['q'],119,4))
  groups.setdefault((m['name'],m['ticks'],m['repeat']),{})[m['legacy']]=(r,values)
 cases=[json.loads(x)for x in(R/'tests/benchmark-cases.jsonl').read_text().splitlines()];assert len(cases)==19
 v5={};v5total=0
 for index,c in enumerate(cases):
  records,oldruns,_,summary=packets(R/f"logs/v5-{index:02d}-{c['name']}-{c['count']}-raw.jsonl",8);v5total+=len(records);keys=list(oldruns);assert len(keys)==5
  for repeat,idx in enumerate(keys[2:]):
   old=oldruns[idx];oldvalues=[n(records[idx+1+i]['q'],119,4)for i in range(16)];v5[(c['name'],c['count'],repeat)]=(old,oldvalues)
 comparisons=[]
 for c in cases:
  results=[]
  for repeat in range(3):
   a,av=groups[(c['name'],c['count'],repeat)][False];b,bv=groups[(c['name'],c['count'],repeat)][True];old,ov=v5[(c['name'],c['count'],repeat)]
   assert av==bv==ov;same_useful(bytes.fromhex(a['post']),bytes.fromhex(b['post']));assert bytes.fromhex(b['post'])[8:158]==bytes.fromhex(old['post'])[8:158]
   results.append((a,b))
  af=statistics.median(x[0]['cycles']for x in results);base=statistics.median(x[1]['cycles']for x in results)
  comparisons.append(dict(name=c['name'],ticks=c['count'],fast_cycles=af,legacy_cycles=base,kernel_speedup=base/af,engine_speedup=(base+3)/(af+3),bulk_ticks=results[0][0]['bulk_ticks'],source_skips=results[0][0]['source_skips'],fpga_nominal_ns=af*20,engine_nominal_ns=(af+3)*20,cycles_min=min(x[0]['cycles']for x in results),cycles_max=max(x[0]['cycles']for x in results)))
 cpu=load(R/'logs/cpu-benchmark.jsonl');assert len(cpu)==41
 for c in comparisons:
  cs=[x for x in cpu if x['name']==c['name']and x['ticks_per_job']==c['ticks']];assert len(cs)==(3 if c['name']=='sparse_memory'else 2)
  selected=min(cs,key=lambda x:x['median_ns']);c.update(cpu_method=selected['method'],cpu_median_ns=selected['median_ns'],cpu_min_ns=selected['min_ns'],cpu_max_ns=selected['max_ns'],cpu_over_fpga=selected['median_ns']/c['fpga_nominal_ns'],cpu_over_engine=selected['median_ns']/c['engine_nominal_ns'])
 examples={};examplepops={}
 for path in sorted((R/'logs').glob('example-*-raw.jsonl')):
  _,_,pops,summary=packets(path);examples[path.stem]=summary;examplepops[path.stem]=pops
 assert len(examples)==9
 old,_,oldframes,olds=packets(R/'logs/v5-feedback-lossless-raw.jsonl',8)
 assert examplepops['example-feedback-lossless-fast-raw']==examplepops['example-feedback-lossless-legacy-raw']==oldframes and len(oldframes)==16
 for path in [R/'logs/client-lossless-frames.jsonl']:
  data=load(path);assert len(data)==100
  for ep,x in enumerate(data,1):
   q=bytes.fromhex(x['reply']);assert q[:4]==b'MCN6'and binascii.crc_hqx(q[:158],65535)==n(q,158,2)and n(q,47,4)==ep and n(q,45,2)==3
   assert n(q,55,4)==((((ep-1)*17)*37)^0xa55a)&65535 and n(q,59,4)==ep%32
  assert 'CLIENT_LOSSLESS_PASS' in text(path)
 cleanup,_,_,clean=packets(R/'logs/cleanup-raw.jsonl');assert len(cleanup)==2 and not any(cleanup[-1]['q'][8:158])
 summary=dict(primary_fast=fs,primary_legacy=ss,benchmark=bs,v5_baseline_requests=v5total+olds['requests'],v6_recorded_requests=fs['requests']+ss['requests']+bs['requests']+sum(x['requests']for x in examples.values())+2,matched_cases=19,measured_pairs=57,cpu_candidate_records=41,fpga_kernel_faster_cases=sum(x['cpu_over_fpga']>1 for x in comparisons),fpga_engine_faster_cases=sum(x['cpu_over_engine']>1 for x in comparisons),client_exact_frames=100,lossless_feedback_exact_frames=16,bitstream_sha256=hashlib.sha256((R/'artifacts/mcpu_banked.bit').read_bytes()).hexdigest(),comparisons=comparisons,examples=examples)
 (R/'artifacts/results.json').write_text(json.dumps(summary,indent=2)+'\n')
 with(R/'artifacts/comparisons.csv').open('w',newline='')as f:w=csv.DictWriter(f,fieldnames=comparisons[0]);w.writeheader();w.writerows(comparisons)
 print(json.dumps({k:v for k,v in summary.items()if k not in['comparisons','examples']},indent=2))
 for c in comparisons:print(c['name'],c['ticks'],'cycles',c['fast_cycles'],c['legacy_cycles'],'speedup',round(c['kernel_speedup'],3),'CPU/FPGA',round(c['cpu_over_fpga'],4),c['cpu_method'])
if __name__=='__main__':main()