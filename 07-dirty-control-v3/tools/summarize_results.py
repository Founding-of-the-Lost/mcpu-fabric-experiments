"""Offline decode/compare of saved v3 physical packets; no live-device access."""
from pathlib import Path
import binascii,csv,hashlib,json
ROOT=Path(__file__).resolve().parents[1]
def load(path):return [json.loads(s) for s in path.read_text().splitlines() if s.startswith('{')]
def main():
 records=load(ROOT/'logs/physical-raw.jsonl');runs=[];maps=[0]*32;rules=[0]*16;thresholds=[1]*16;previous=None;rejected=0
 for item in records:
  p=bytes.fromhex(item['request']);q=bytes.fromhex(item['response'])
  assert len(p)==24 and len(q)==640 and q[:4]==b'MCD3'
  assert binascii.crc_hqx(q[:638],0xffff)==int.from_bytes(q[638:],'little')
  assert q[4:6]==bytes([p[4],p[3]])
  def n(offset,width):return int.from_bytes(q[offset:offset+width],'little')
  if q[6]:
   assert previous is not None and q[7:638]==previous[7:638]
   rejected+=1
  else:
   assert binascii.crc_hqx(p[2:22],0xffff)==int.from_bytes(p[22:],'little')
   assert p[2]==6
   if p[3]==1:maps=[0]*32;rules=[0]*16;thresholds=[1]*16
   if p[3]==2:maps[p[6]]=int.from_bytes(p[7:9],'little')
   if p[3]==3:rules[p[6]]=p[7];thresholds[p[6]]=int.from_bytes(p[8:16],'little')
   if p[3]==8:
    config_id=hashlib.sha256(json.dumps([maps,rules,thresholds]).encode()).hexdigest()
    r=dict(mode=n(94,1),frames=n(88,2),beats=n(90,2),shift=n(93,1),pattern=n(92,1),seed=n(84,4),bank_mask=n(624,4),
     cycles=n(16,8),verify_cycles=n(24,8),accepted=n(32,8),changed=n(40,8),reductions=n(48,8),compute_reads=n(56,4),trace=n(60,4),emitted=n(64,8),errors=n(78,2),
     region_records=q[96:608].hex(),config_id=config_id)
    limit=r['beats'] or 2048
    assert r['cycles']==r['frames']*(3*limit+17)+r['reductions']
    assert r['reductions']<=32*r['frames']
    if r['mode']&1:assert r['reductions']==32*r['frames']
    assert r['accepted']==r['frames']*limit*r['bank_mask'].bit_count()
    assert r['compute_reads']==(r['cycles']*32 if r['mode']&8 else r['accepted'])
    assert r['verify_cycles']==4098*r['frames']
    assert r['errors']==bool(r['mode']&4)
    runs.append(r)
  previous=q
 assert len(records)==692 and len(runs)==112
 groups={}
 for r in runs:
  key=tuple(r[k] for k in ['config_id','frames','beats','shift','pattern','seed','bank_mask'])+(r['mode']&6,)
  groups.setdefault(key,{}).setdefault(r['mode'],[]).append(r)
 comparisons=[]
 for group in groups.values():
  base=next(iter(group))&6;wanted=[base,base|1,base|8,base|9]
  if not all(mode in group for mode in wanted):continue
  values=[group[mode][0] for mode in wanted];a,b,c,d=values
  for field in ['accepted','changed','trace','emitted','errors','region_records']:
   assert all(v[field]==a[field] for v in values),field
  assert a['cycles']==c['cycles'] and b['cycles']==d['cycles']
  assert a['reductions']==c['reductions'] and b['reductions']==d['reductions']
  comparisons.append(dict(snapshot=bool(base&2),bank_mask=a['bank_mask'],frames=a['frames'],beats=a['beats'],pattern=a['pattern'],
   dirty_cycles=a['cycles'],full_cycles=b['cycles'],full_over_dirty=b['cycles']/a['cycles'],dirty_reductions=a['reductions'],full_reductions=b['reductions'],
   gated_dirty_compute_reads=a['compute_reads'],ungated_dirty_compute_reads=c['compute_reads'],dirty_read_enable_ratio=c['compute_reads']/a['compute_reads'],
   gated_full_compute_reads=b['compute_reads'],ungated_full_compute_reads=d['compute_reads'],full_read_enable_ratio=d['compute_reads']/b['compute_reads']))
 assert len(comparisons)==14
 summary=dict(requests=len(records),run_commands=len(runs),normal_runs=sum(not(r['mode']&4) for r in runs),expected_fault_runs=sum(bool(r['mode']&4) for r in runs),
  frames=sum(r['frames'] for r in runs),observations=sum(r['accepted'] for r in runs),rejected_snapshots_preserved=rejected,matched_control_groups=len(comparisons),
  max_compute_speedup=max(c['full_over_dirty'] for c in comparisons),max_nonzero_reduction_ratio=max(c['full_reductions']/c['dirty_reductions'] for c in comparisons if c['dirty_reductions']),
  max_compute_read_enable_ratio=max(c['full_read_enable_ratio'] for c in comparisons),bitstream_sha256=hashlib.sha256((ROOT/'artifacts/mcpu_banked.bit').read_bytes()).hexdigest(),comparisons=comparisons,runs=runs)
 (ROOT/'artifacts/results.json').write_text(json.dumps(summary,indent=2)+'\n')
 with (ROOT/'artifacts/comparisons.csv').open('w',newline='') as f:
  w=csv.DictWriter(f,fieldnames=list(comparisons[0]));w.writeheader();w.writerows(comparisons)
 text=f"""# Dirty-state v3 physical results

{summary['requests']} recorded requests and {summary['run_commands']} autonomous runs covered {summary['frames']} frames and {summary['observations']:,} accepted values. All {summary['normal_runs']} normal runs matched the independent raw-memory Rust reference; one deliberately corrupted bank summary was detected. {rejected} rejected commands preserved exposed state. The host compared every reply byte including CRC. Offline decoding independently verifies CRC, metadata, counter equations and matched control results.

Fourteen matched groups compare dirty/full rebuilding and gated/ungated controls with identical maps, rules, thresholds, inputs and publications. All512 region-record bytes, accepted/changed counts, trace, logical publication counts and checker results agree within each group. Diagnostic control modes run on the same physical image; they are our internal architecture controls, not CPU competitors.

| Input | Active-bank mask | Pattern | Dirty/full cycles | Dirty/full bank visits | Compute speedup | Full-mode read-enable ratio |
| --- | --- | --- | --- | --- | --- | --- |
"""
 for c in comparisons:text+=f"| {'snapshot' if c['snapshot'] else 'addressed'} | 0x{c['bank_mask']:08x} | {c['pattern']} | {c['dirty_cycles']}/{c['full_cycles']} | {c['dirty_reductions']}/{c['full_reductions']} | {c['full_over_dirty']:.3f}x | {c['full_read_enable_ratio']:.2f}x |\n"
 text+='''
## Interpretation

Dirty-bank tracking reduces only the summary work invalidated by actual changes. A single changed mapped bank needs4bank visits across4frames versus128for full rebuilding; unchanged zero data eliminates all128visits. On the tested small16-beat zero traces, timed compute improves388to260clocks(1.492x); unchanged nonzero snapshot traces improve388to292(1.329x). Dense changing cases retain the full bank work, with no cycle benefit. Active-lane gating avoids touching inactive banks; the largest scheduled read-enable reduction is145x in the one-active-bank full-rebuild control. This is a count of read-port enables during compute, not145x speed or power savings.

The independent full checker is still enabled and scans65,536words/frame, costing4098clocks/frame outside compute timing. Initialization and fixed640-byte UART replies also remain outside compute. They greatly reduce or hide kernel-speed improvements in complete request latency. A full65,536-value zero snapshot saves only32summary clocks/frame from a scan that already takes6144input clocks. This revision does not solve the full-snapshot input-scanning bottleneck.

Mapped-netlist inspection confirms actual read-B enable control on all32RAMB36primitives, not merely an output-holding mux. Write-port enable remains constant1withwrite-enable controls, and global clock distribution remains active. Operand-register enables reduce captures; combinational and other circuit activity still exists. Adding cached bank state has resource costs. Neither operation counts nor vectorless estimates establish energy savings.

Configuration changes are dependencies too: membership edits rebuild from retained data, and threshold/rule edits re-evaluate current aggregates without unnecessary bank reduction. Physical tests include previously unmapped data becoming mapped, threshold crossings without new values, repeated writes/addresses, bank-boundary/raw readback, selective valid lanes and maximum128-frame runs. This remains a bounded additive engine with a common row schedule, not arbitrary asynchronous sources, a general ISA, timers or a full crossbar.

CPU package-energy telemetry is analyzed separately in CPU-ENERGY.md. Actual FPGA board/current power was not measured; the default unplaced/vectorless estimate was rejected. No FPGA/CPU energy-efficiency ratio, new desktop speed superiority or general resource-scaling claim follows. Previous v2 CPU comparisons and earlier papers remain preserved; this new control suite does not substitute for an equivalently optimized CPU dirty-region benchmark.
'''
 (ROOT/'RESULTS.md').write_text(text)
 print(json.dumps({k:v for k,v in summary.items() if k not in ('comparisons','runs')},indent=2))
if __name__=='__main__':main()