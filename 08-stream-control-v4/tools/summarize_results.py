"""Offline CRC/counter and cross-revision audit of saved physical packets."""
from pathlib import Path
import binascii,hashlib,json,csv
ROOT=Path(__file__).resolve().parents[1]
def decode(path,version):
 records=[json.loads(x) for x in path.read_text().splitlines() if x.startswith('{')];runs=[];maps=[0]*32;rules=[0]*16;thresholds=[1]*16;previous=None;rejected=0
 for item in records:
  p=bytes.fromhex(item['request']);q=bytes.fromhex(item['response'])
  assert len(p)==24 and len(q)==640 and q[:4]==(b'MCP4' if version==7 else b'MCD3')
  assert binascii.crc_hqx(q[:638],65535)==int.from_bytes(q[638:],'little')
  assert q[4:6]==bytes([p[4],p[3]])
  n=lambda o,w:int.from_bytes(q[o:o+w],'little')
  if q[6]:
   assert previous is not None and q[7:638]==previous[7:638];rejected+=1
  else:
   assert p[2]==version and binascii.crc_hqx(p[2:22],65535)==int.from_bytes(p[22:],'little')
   if p[3]==1:maps=[0]*32;rules=[0]*16;thresholds=[1]*16
   if p[3]==2:maps[p[6]]=int.from_bytes(p[7:9],'little')
   if p[3]==3:rules[p[6]]=p[7];thresholds[p[6]]=int.from_bytes(p[8:16],'little')
   if p[3]==8:
    r={k:n(o,w) for k,o,w in [('mode',94,1),('frames',88,2),('beats',90,2),('shift',93,1),('pattern',92,1),('seed',84,4),('bank_mask',624,4),('cycles',16,8),('verify_cycles',24,8),('accepted',32,8),('changed',40,8),('reductions',48,8),('compute_reads',56,4),('trace',60,4),('emitted',64,8),('errors',78,2)]}
    r.update(region_records=q[96:608].hex(),events=q[72:78].hex()+q[620:624].hex(),config_id=hashlib.sha256(json.dumps([maps,rules,thresholds]).encode()).hexdigest())
    b=r['beats'] or 2048;f=r['frames'];fast=version==7 and r['mode']&2 and not r['mode']&16
    assert r['cycles']==f*((b+2 if fast else 3*b)+17)+r['reductions']
    assert r['verify_cycles']==f*(2050 if version==7 and not r['mode']&16 else 4098)
    assert r['accepted']==f*b*r['bank_mask'].bit_count()
    assert r['compute_reads']==(32*r['cycles'] if r['mode']&8 else r['accepted'])
    assert r['errors']==bool(r['mode']&4)
    r['engine_cycles']=2050+f+r['cycles']+r['verify_cycles'];runs.append(r)
  previous=q
 return records,runs,rejected
FIELDS=['accepted','changed','trace','emitted','errors','region_records','events']
KEYS=['config_id','frames','beats','shift','pattern','seed','bank_mask','mode']
def key(r,slow=False):return tuple((r[k]&~16 if k=='mode' and slow else r[k]) for k in KEYS)
def equal(a,b):
 for f in FIELDS:assert a[f]==b[f],f

def main():
 records,runs,rejected=decode(ROOT/'logs/physical-raw.jsonl',7)
 assert len(records)==802 and len(runs)==148
 oldrecords,oldruns,_=decode(ROOT.parent/'dirty-control-v3/logs/physical-raw.jsonl',6)
 new={key(r):r for r in runs};cross=[];seen=set()
 for old in oldruns:
  k=key(old)
  if old['errors'] or k in seen:continue
  seen.add(k);r=new[k];equal(old,r)
  cross.append(dict(frames=r['frames'],beats=r['beats'],mode=r['mode'],pattern=r['pattern'],old_compute=old['cycles'],new_compute=r['cycles'],compute_ratio=old['cycles']/r['cycles'],checked_ratio=(old['cycles']+old['verify_cycles'])/(r['cycles']+r['verify_cycles']),engine_ratio=old['engine_cycles']/r['engine_cycles']))
 pairs=[]
 for slow in runs:
  if not slow['mode']&16:continue
  fast=new[key(slow,True)];equal(slow,fast)
  pairs.append(dict(beats=slow['beats'],pattern=slow['pattern'],frames=slow['frames'],compute_ratio=slow['cycles']/fast['cycles'],checked_ratio=(slow['cycles']+slow['verify_cycles'])/(fast['cycles']+fast['verify_cycles']),engine_ratio=slow['engine_cycles']/fast['engine_cycles'],fast_engine_cycles=fast['engine_cycles'],slow_engine_cycles=slow['engine_cycles']))
 assert len(pairs)==18
 controls={}
 for r in runs:
  k=tuple(r[k] for k in KEYS if k!='mode')+(r['mode']&6,)
  controls.setdefault(k,{}).setdefault(r['mode'],r)
 matched_controls=0
 for group in controls.values():
  base=next(iter(group))&6;modes=[base,base|1,base|8,base|9]
  if not all(m in group for m in modes):continue
  a,b,c,d=[group[m] for m in modes]
  for other in [b,c,d]:equal(a,other)
  assert a['cycles']==c['cycles'] and b['cycles']==d['cycles']
  assert a['reductions']==c['reductions'] and b['reductions']==d['reductions']
  matched_controls+=1
 assert matched_controls==14
 result=dict(requests=len(records),run_commands=len(runs),normal_runs=sum(not r['errors'] for r in runs),expected_fault_runs=sum(bool(r['errors']) for r in runs),frames=sum(r['frames'] for r in runs),observations=sum(r['accepted'] for r in runs),rejected_snapshots_preserved=rejected,matched_revision_cases=len(cross),matched_schedule_pairs=len(pairs),matched_dirty_enable_groups=matched_controls,bitstream_sha256=hashlib.sha256((ROOT/'artifacts/mcpu_banked.bit').read_bytes()).hexdigest(),schedule_pairs=pairs,revision_comparisons=cross,runs=runs)
 (ROOT/'artifacts/results.json').write_text(json.dumps(result,indent=2)+'\n')
 for name,rows in [('schedule-comparisons',pairs),('revision-comparisons',cross)]:
  with (ROOT/f'artifacts/{name}.csv').open('w',newline='') as f:
   w=csv.DictWriter(f,fieldnames=rows[0]);w.writeheader();w.writerows(rows)
 print(json.dumps({k:v for k,v in result.items() if not isinstance(v,list)},indent=2))
 print('AUDIT_PASS max compute/checked/engine',*[max(r[k] for r in pairs) for k in ['compute_ratio','checked_ratio','engine_ratio']])
if __name__=='__main__':main()