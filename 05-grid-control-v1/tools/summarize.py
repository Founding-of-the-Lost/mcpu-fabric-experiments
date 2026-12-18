"""Offline report worker. Reads saved raw FPGA packets and CPU timings only.
Outputs decoded physical JSON, matched CSV/Markdown and scientific SVG figures.
Does not open hardware, train, benchmark or evaluate imported expressions.
"""
from pathlib import Path
import binascii,csv,json,hashlib
ROOT=Path(__file__).resolve().parents[1]
def lines(path):
 raw=path.read_bytes();text=raw.decode('utf-16' if raw[:2] in (b'\xff\xfe',b'\xfe\xff') else 'utf-8-sig')
 return [json.loads(s) for s in text.splitlines() if s.startswith('{')]
def main():
 records=lines(ROOT/'logs/physical-raw.jsonl');runs=[];status_counts={};previous=None;bad_unchanged=0
 for record in records:
  request=bytes.fromhex(record['request']);reply=bytes.fromhex(record['response'])
  assert len(reply)==640 and reply[:4]==b'MCG1'
  assert binascii.crc_hqx(reply[:638],0xffff)==int.from_bytes(reply[638:],'little')
  assert reply[4]==(request[4] if len(request)>4 else 0)
  assert reply[5]==(request[3] if len(request)>3 else 0)
  status=reply[6];status_counts[status]=status_counts.get(status,0)+1
  if status:
   assert previous is not None
   assert reply[:4]+reply[7:638]==previous[:4]+previous[7:638], 'Rejected request changed a snapshot'
   bad_unchanged+=1
  previous=reply
  if len(request)==24 and request[3]==8 and status==0:
   def n(p,w):return int.from_bytes(reply[p:p+w],'little')
   item=dict(fanout=record['fanout'],mode=n(94,1),frames=n(88,2),updates=n(90,2),shift=n(93,1),pattern=n(92,1),seed=n(84,4),
    cycles=n(16,8),verify_cycles=n(24,8),accepted=n(32,8),changed=n(40,8),region_ops=n(48,8),emitted=n(64,8),
    errors=n(78,2),trace=n(60,4),grid_fingerprint=n(56,4),first_bad=n(95,1),serial_seconds=record['serial_seconds'])
   assert item['verify_cycles']==item['frames']*196625
   assert item['errors']==(1 if item['mode']&4 else 0)
   runs.append(item)
 assert len(runs)==108, len(runs)
 cpu=[x for x in lines(ROOT/'logs/cpu-bench.jsonl') if x.get('type')=='cpu'];assert len(cpu)==24
 comparisons=[]
 for c in cpu:
  chosen=[r for r in runs if r['fanout']==c['fanout'] and (r['mode']&2)==c['flags'] and r['frames']==c['frames'] and r['updates']==c['updates'] and r['shift']==c['shift'] and r['pattern']==c['pattern'] and r['seed']==0x1234 and not r['mode']&4]
  inc=[r for r in chosen if not r['mode']&1];full=[r for r in chosen if r['mode']&1];assert len(inc)==len(full)==2
  for selected in (inc,full):
   for field in ['cycles','verify_cycles','accepted','changed','region_ops','emitted','trace','grid_fingerprint']:
    assert selected[0][field]==selected[1][field]
  a,b=inc[0],full[0];assert a['trace']==b['trace']==c['trace'];assert a['emitted']==b['emitted']==c['emitted']
  fpga_ns=a['cycles']*20
  comparisons.append(dict(fanout=c['fanout'],contract='snapshot' if c['flags'] else 'updates',frames=c['frames'],updates=c['updates'],shift=c['shift'],pattern=c['pattern'],
    fpga_incremental_cycles=a['cycles'],fpga_full_control_cycles=b['cycles'],internal_control_ratio=b['cycles']/a['cycles'],
    fpga_nominal_ns=fpga_ns,cpu_median_ns=c['median_ns'],cpu_min_ns=c['min_ns'],cpu_max_ns=c['max_ns'],cpu_over_fpga=c['median_ns']/fpga_ns,
    fpga_over_cpu=fpga_ns/c['median_ns'],accepted=a['accepted'],changed=a['changed'],region_ops=a['region_ops'],emitted=a['emitted']))
 summary=dict(physical_requests=len(records),accepted_run_commands=len(runs),normal_runs=sum(not(r['mode']&4) for r in runs),expected_fault_runs=sum(bool(r['mode']&4) for r in runs),
  total_run_frames=sum(r['frames'] for r in runs),total_run_observations=sum(r['accepted'] for r in runs),status_counts=status_counts,
  rejected_request_snapshots_unchanged=bad_unchanged,matched_cases=len(comparisons),cpu_faster_cases=sum(c['cpu_over_fpga']<1 for c in comparisons),
  fpga_over_cpu_min=min(c['fpga_over_cpu'] for c in comparisons),fpga_over_cpu_max=max(c['fpga_over_cpu'] for c in comparisons),
  clock_hz_nominal=50000000,clock_independently_calibrated=False,
  bitstream_sha256=hashlib.sha256((ROOT/'artifacts/mcpu_grid.bit').read_bytes()).hexdigest(),
  scope='Separately measured warm-RAM CPU vs internally fed FPGA components; not end-to-end performance or energy',runs=runs,comparisons=comparisons)
 (ROOT/'artifacts/results.json').write_text(json.dumps(summary,indent=2)+'\n')
 with (ROOT/'artifacts/comparisons.csv').open('w',newline='') as f:
  w=csv.DictWriter(f,fieldnames=list(comparisons[0]));w.writeheader();w.writerows(comparisons)
 rows=['| Fan-out | Input | Frames | Updates | Pattern / shift | FPGA cycles | CPU median ns | FPGA / CPU time |','| --- | --- | --- | --- | --- | --- | --- | --- |']
 for c in comparisons:rows.append(f"| {c['fanout']} | {c['contract']} | {c['frames']} | {c['updates']} | {c['pattern']} / {c['shift']} | {c['fpga_incremental_cycles']:,} | {c['cpu_median_ns']:,.1f} | {c['fpga_over_cpu']:.3f}x |")
 conclusion=f"The CPU was faster in {summary['cpu_faster_cases']} of 24 matched component cases. The nominal FPGA/CPU time ratio ranged from {summary['fpga_over_cpu_min']:.3f}x to {summary['fpga_over_cpu_max']:.3f}x. Values above 1 mean the FPGA took longer."
 text='# Grid-control v1 results\n\n'+conclusion+'\n\n## Physical correctness\n\n'+f"{len(records)} raw command/reply records passed independent CRC/metadata decoding. {len(runs)} accepted autonomous runs covered {summary['total_run_frames']} frames and {summary['total_run_observations']:,} logical observations. Normal runs had zero checker errors; one deliberately corrupted aggregate was detected. Runtime Rust compared every defined snapshot field except the separately measured configuration-cycle counter, including every committed region sum, squared sum, nonzero/member count, threshold, events and compute/verification counters.\n\n"+'\n'.join(rows)+'''\n\n## Interpretation\n\nThis is a working bounded programmable memory/control layer: retained128KiB grid,16overlapping regions, runtime tile maps/rules, ordered writes and publication barriers. It does not demonstrate speed superiority to the measured PC. Internal comparisons with cached full recomputation are controls, not the main CPU competitor. The CPU baseline already maintains incremental state and skips unchanged16-cell chunks; it avoids much of the same redundant work.\n\nThe FPGA currently spends four clocks per input plus17 per publication and uses a50MHz nominal clock. Complete snapshots still require65,536observations/frame. On-chip parallel region updates therefore do not automatically exceed CPU cache and instruction throughput. A streaming/pipelined or wider architecture would be a different implementation and requires fresh tests.\n\nCPU trace construction, allocation, reset and correctness checks are outside CPU timing. Hardware initialization, verification and UART are outside hardware compute cycles; configuration and verifier costs are reported separately. Times are separate component measurements, not end-to-end deployment results. No clock calibration, CPU frequency/affinity locking, power, external DDR, PCIe or GPIO scalability measurement. The32-bit diagnostic fingerprints can collide and do not replace direct state comparisons.\n'''
 (ROOT/'RESULTS.md').write_text(text)
 try:
  import matplotlib
  matplotlib.use('Agg')
  import matplotlib.pyplot as plt
  matplotlib.rcParams['svg.fonttype']='none'
  fig,axes=plt.subplots(3,1,figsize=(10,9),layout='constrained')
  labels=['16 updates','1024 updates','Sparse snapshot','Dense snapshot','Static snapshot','Zero snapshot','Repeat address','Extreme snapshot']
  for ax,fanout in zip(axes,[1,4,16]):
   cs=[c for c in comparisons if c['fanout']==fanout]
   ax.bar([i-.18 for i in range(8)],[c['cpu_median_ns'] for c in cs],width=.36,label='CPU incremental',color='#416f9d')
   ax.bar([i+.18 for i in range(8)],[c['fpga_nominal_ns'] for c in cs],width=.36,label='FPGA incremental, nominal50MHz',color='#a34c43')
   ax.set_yscale('log');ax.set_xticks(range(8),labels,rotation=15,ha='right');ax.set_ylabel('ns per declared trace');ax.set_title(f'Dependency fan-out {fanout}');ax.legend(fontsize=8)
  fig.suptitle('Separate component measurements; lower is faster; transfer/setup excluded')
  fig.savefig(ROOT/'artifacts/cpu-fpga-components.svg');plt.close(fig)
 except ImportError:pass
 print(json.dumps({k:v for k,v in summary.items() if k not in ('runs','comparisons')},indent=2))
if __name__=='__main__':main()