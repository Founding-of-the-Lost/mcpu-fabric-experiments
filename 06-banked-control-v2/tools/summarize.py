"""Offline saved-packet/results decoder; no device access or benchmark execution."""
from pathlib import Path
import binascii,csv,hashlib,json
ROOT=Path(__file__).resolve().parents[1]
def records(path):
 return [json.loads(line) for line in path.read_text(encoding='utf-8-sig').splitlines() if line.startswith('{')]
def main():
 raw=records(ROOT/'logs/physical-raw.jsonl'); cpu=records(ROOT/'logs/cpu-bench.jsonl')
 maps=[0]*32;runs=[];prior=None;rejected=0
 for record in raw:
  p=bytes.fromhex(record['request']);q=bytes.fromhex(record['response'])
  assert len(p)==24 and len(q)==640 and q[:4]==b'MCB2'
  assert binascii.crc_hqx(q[:638],0xffff)==int.from_bytes(q[638:],'little')
  assert q[4:6]==bytes([p[4],p[3]])
  def n(at,width): return int.from_bytes(q[at:at+width],'little')
  status=q[6]
  if status:
   assert prior is not None and q[7:638]==prior[7:638], 'Rejected command mutated snapshot'
   rejected+=1
  else:
   assert binascii.crc_hqx(p[2:22],0xffff)==int.from_bytes(p[22:],'little')
   if p[3]==1:maps=[0]*32
   if p[3]==2:maps[p[6]]=int.from_bytes(p[7:9],'little')
   if p[3]==8:
    c=dict(flags=n(94,1),frames=n(88,2),updates=n(90,2),shift=n(93,1),pattern=n(92,1),seed=n(84,4),
     cycles=n(16,8),verify_cycles=n(24,8),accepted=n(32,8),changed=n(40,8),trace=n(60,4),emitted=n(64,8),errors=n(78,2),maps=list(maps))
    limit=c['updates'] or 2048
    assert c['cycles']==c['frames']*(3*limit+49)
    assert c['accepted']==c['frames']*limit*32
    assert c['verify_cycles']==c['frames']*4098
    assert c['errors']==bool(c['flags']&4)
    c['region_records']=q[96:608].hex();runs.append(c)
  prior=q
 assert len(raw)==612 and len(runs)==56
 key=lambda c:tuple(c[k] for k in ['fanout','flags','frames','updates','shift','pattern','seed'])
 groups={}
 for c in cpu:groups.setdefault(key(c),[]).append(c)
 assert len(groups)==24 and len(cpu)==87
 comparisons=[]
 for group in groups.values():
  chosen=min(group,key=lambda c:c['median_ns'])
  fanout=chosen['fanout'];expected_maps=[sum(1<<((b+i)%16) for i in range(fanout)) for b in range(32)]
  found=[r for r in runs if r['maps']==expected_maps and all(r[k]==chosen[k] for k in ['flags','frames','updates','shift','pattern','seed'])]
  assert len(found)==2
  for field in ['cycles','verify_cycles','accepted','changed','trace','emitted','region_records']:assert found[0][field]==found[1][field]
  a=found[0]
  for c in group:assert a['trace']==c['trace'] and a['emitted']==c['emitted']
  hardware_ns=a['cycles']*20
  comparisons.append(dict(fanout=fanout,flags=chosen['flags'],frames=a['frames'],updates=a['updates'],shift=a['shift'],pattern=a['pattern'],
   accepted=a['accepted'],changed=a['changed'],fpga_cycles=a['cycles'],fpga_nominal_ns=hardware_ns,
   cpu_selected_method=chosen['method'],cpu_median_ns=chosen['median_ns'],cpu_min_ns=chosen['min_ns'],cpu_max_ns=chosen['max_ns'],
   cpu_over_fpga=chosen['median_ns']/hardware_ns,fpga_over_cpu=hardware_ns/chosen['median_ns']))
 summary=dict(requests=len(raw),run_commands=len(runs),normal_runs=sum(not(r['flags']&4) for r in runs),expected_fault_runs=sum(bool(r['flags']&4) for r in runs),
  frames=sum(r['frames'] for r in runs),observations=sum(r['accepted'] for r in runs),rejected_snapshots_preserved=rejected,
  matched_cases=len(comparisons),cpu_methods_measured=len(cpu),fpga_faster_cases=sum(c['cpu_over_fpga']>1 for c in comparisons),
  min_cpu_over_fpga=min(c['cpu_over_fpga'] for c in comparisons),max_cpu_over_fpga=max(c['cpu_over_fpga'] for c in comparisons),
  nominal_clock_hz=50000000,clock_calibrated=False,bitstream_sha256=hashlib.sha256((ROOT/'artifacts/mcpu_banked.bit').read_bytes()).hexdigest(),comparisons=comparisons,runs=runs)
 (ROOT/'artifacts/results.json').write_text(json.dumps(summary,indent=2)+'\n')
 with (ROOT/'artifacts/comparisons.csv').open('w',newline='') as f:
  w=csv.DictWriter(f,fieldnames=list(comparisons[0]));w.writeheader();w.writerows(comparisons)
 table=['| Fan-out | Input | Pattern / shift | FPGA us | CPU us | CPU method | CPU / FPGA time |','| --- | --- | --- | --- | --- | --- | --- |']
 for c in comparisons:table.append(f"| {c['fanout']} | {'snapshot' if c['flags']&2 else str(c['updates'])+' updates/bank'} | {c['pattern']} / {c['shift']} | {c['fpga_nominal_ns']/1000:.3f} | {c['cpu_median_ns']/1000:.3f} | {c['cpu_selected_method']} | {c['cpu_over_fpga']:.3f}x |")
 text=f"""# Bank-parallel v2 physical results

Nominal FPGA compute time was below the selected CPU median in {summary['fpga_faster_cases']} of 24 matched component cases against the faster measured CPU method for each case. CPU/FPGA time ranged from {summary['min_cpu_over_fpga']:.3f}x to {summary['max_cpu_over_fpga']:.3f}x; above 1 favors the FPGA. Selecting the best CPU method per case is an optimistic CPU envelope, not a measured adaptive selection policy.

## Correctness evidence

{len(raw)} recorded requests, {len(runs)} autonomous runs, {summary['frames']} frames and {summary['observations']:,} observations. All {summary['normal_runs']} normal runs matched the raw-memory Rust oracle; one injected bank-summary fault was detected. The host checked every reply byte including region statistics, thresholds, events and counters. Offline decoding independently checked CRC, metadata, timing equations and matched repeats. {rejected} rejected commands preserved exposed state. Two RTL simulators passed 553 engine transactions from 554 fixtures; the CRC-corrupt fixture is checked in the UART/physical suites. UART simulation passed 14 transactions. All 65,536 retained words were directly read in two standalone RAM patterns (131,072 patterned writes and 131,072 raw read checks, plus initial clear). Physical direct reads cover all bank boundaries and random locations; walking-bit writes/readback cover all 32 banks. Finite evidence, not an exhaustive hardware proof.

## Matched timing results

"""+'\n'.join(table)+"""

## Meaning and limits

The redesign physically uses 32 independent banks/compare-update lanes and a three-clock input beat, then factors additive region statistics through bank summaries. Runtime configuration works without a new bitstream. The region vocabulary changed to unions of complete banks; this is not a drop-in replacement for v1's finer tile maps. No arbitrary processor, timer/GPIO, DDR or PCIe interface is implemented.

Hardware timing includes source generation, memory reads/writes, comparison, summary updates, reduction and publication. Initialization, checker and UART are excluded and must be included for deployment latency. CPU timings include retained data updates, bank/region summaries, publication and trace folding; reset, allocation, input construction and correctness checks are excluded. Snapshot CPU candidates include unchanged-chunk incremental processing and full-bank recomputation with retained-memory copying. Each was measured with sparse-bit region reduction and with an additional dense-membership fast path; addressed inputs also have a packed shared-row candidate; all87 candidate records are retained. Both have frame-by-frame raw-memory/aggregate checks outside timing. Eight trials/candidate, >=50 ms each; no frequency or affinity locking. Warm-RAM input, 128 KiB retained state, one CPU thread. No beyond-cache, end-to-end throughput, energy or real sensor workload claim. Bank-specific input values are generated internally on one shared row schedule, not delivered through measured external hardware. This is not a full crossbar or32independent asynchronous request queues. A nominal schedule-derived input ceiling is not an external-bandwidth measurement.

Route timing is an open-tool estimate at nominal 50 MHz, not independent oscillator calibration or full vendor timing signoff. The fixed 640-byte debug reply always sends all region records; logical event suppression is not packed wire traffic reduction. Statistical summaries and fingerprints are not collision-free identities. Original work and v1 backup remain preserved.
"""
 text+=f"\n\nThe largest nominal advantage is only{summary['max_cpu_over_fpga']:.5f}x (about2.5% in this campaign); with unlocked CPU frequency/scheduling and an uncalibrated FPGA clock, this is near parity, not convincing acceleration evidence. See [V1-COMPARISON.md](V1-COMPARISON.md) for the separate42.33x compute-cycle improvement over five equivalent workloads on our prior FPGA design.\n"
 (ROOT/'RESULTS.md').write_text(text)
 try:
  import matplotlib;matplotlib.use('Agg')
  import matplotlib.pyplot as plt
  fig,axes=plt.subplots(3,1,figsize=(10,9),layout='constrained')
  labels=['1 update/bank','32 updates/bank','Sparse snapshot','Dense snapshot','Static snapshot','Zero snapshot','Repeated address','Peak/zero']
  for ax,fanout in zip(axes,[1,4,16]):
   cs=[c for c in comparisons if c['fanout']==fanout]
   ax.bar([i-.18 for i in range(8)],[c['cpu_median_ns']/1000 for c in cs],.36,label='Best measured CPU method')
   ax.bar([i+.18 for i in range(8)],[c['fpga_nominal_ns']/1000 for c in cs],.36,label='FPGA compute, nominal50MHz')
   ax.set_yscale('log');ax.set_xticks(range(8),labels,rotation=15,ha='right');ax.set_ylabel('microseconds / trace');ax.set_title(f'Region fan-out {fanout}');ax.legend(fontsize=8)
  fig.suptitle('Separate component timings; lower is faster; transfer/setup/checker excluded')
  fig.savefig(ROOT/'artifacts/component-times.svg');plt.close(fig)
 except ImportError:pass
 print(json.dumps({k:v for k,v in summary.items() if k not in ('runs','comparisons')},indent=2))
if __name__=='__main__':main()