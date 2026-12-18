"""Offline optimized CPU-envelope comparison; component timings, not end-to-end."""
from pathlib import Path
import json,hashlib,csv
R=Path(__file__).resolve().parents[1]
def load(p):return [json.loads(s) for s in p.read_text(encoding='utf-8-sig').splitlines() if s.startswith('{')]
def main():
 cpu=[]
 for origin,path in [('v2 historical',R.parent/'banked-control-v2/logs/cpu-bench.jsonl'),('v4 fresh',R/'logs/cpu-fresh.jsonl'),('v4 fresh packed',R/'logs/cpu-packed-fresh.jsonl')]:
  for c in load(path):c['origin']=origin;cpu.append(c)
 assert len(cpu)==135
 runs=json.loads((R/'artifacts/results.json').read_text())['runs'];groups={}
 fields=['fanout','flags','frames','updates','shift','pattern','seed']
 for c in cpu:groups.setdefault(tuple(c[k] for k in fields),[]).append(c)
 assert len(groups)==24
 comparisons=[]
 for group in groups.values():
  c=min(group,key=lambda c:c['median_ns']);fan=c['fanout']
  maps=[sum(1<<((b+i)%16) for i in range(fan)) for b in range(32)]
  config=hashlib.sha256(json.dumps([maps,[3]*16,[(i+1)*200000 for i in range(16)]]).encode()).hexdigest()
  found=[r for r in runs if r['config_id']==config and r['mode']==c['flags'] and r['beats']==c['updates'] and all(r[k]==c[k] for k in ['frames','shift','pattern','seed']) and r['bank_mask']==0xffffffff]
  assert len(found)>=2
  a=found[0]
  assert all(a[k]==b[k] for b in found for k in ['cycles','verify_cycles','accepted','changed','trace','emitted','region_records'])
  assert all(a['trace']==v['trace'] and a['emitted']==v['emitted'] for v in group)
  comparisons.append(dict(fanout=fan,flags=c['flags'],frames=c['frames'],updates=c['updates'],pattern=c['pattern'],shift=c['shift'],fpga_compute_ns=a['cycles']*20,fpga_checked_engine_ns=a['engine_cycles']*20,cpu_median_ns=c['median_ns'],cpu_min_ns=c['min_ns'],cpu_max_ns=c['max_ns'],cpu_method=c['method'],cpu_origin=c['origin'],cpu_over_fpga=c['median_ns']/(a['cycles']*20),fpga_over_cpu=a['cycles']*20/c['median_ns']))
 out=dict(candidate_records=len(cpu),matched_cases=24,fpga_faster_cases=sum(c['cpu_over_fpga']>1 for c in comparisons),max_cpu_over_fpga=max(c['cpu_over_fpga'] for c in comparisons),max_fpga_over_cpu=max(c['fpga_over_cpu'] for c in comparisons),comparisons=comparisons,scope='Best of historical and fresh measured optimized CPU medians; nominal 50MHz FPGA compute only. CPU reset/input preparation/checker/transfers excluded; no affinity/frequency lock.')
 (R/'artifacts/cpu-comparison.json').write_text(json.dumps(out,indent=2)+'\n')
 with (R/'artifacts/cpu-comparison.csv').open('w',newline='') as f:
  w=csv.DictWriter(f,fieldnames=comparisons[0]);w.writeheader();w.writerows(comparisons)
 text='# Optimized CPU component comparison\n\n'+out['scope']+' Selecting the best candidate per case is an optimistic CPU envelope, not a measured adaptive policy. All candidates match the FPGA publication trace and emitted count, with frame-by-frame oracle validation outside CPU timing. CPU is one thread, warm RAM, 128 KiB retained state, eight trials of at least 50 ms each.\n\n'
 text+=f"FPGA compute is below the selected CPU median in {out['fpga_faster_cases']}/24 cases. CPU/FPGA time reaches {out['max_cpu_over_fpga']:.4f}x; the largest FPGA/CPU time is {out['max_fpga_over_cpu']:.3f}x. Near-parity results are not convincing acceleration evidence.\n\n"
 text+='| Fan-out | Input beats | Pattern | FPGA compute us | CPU us | FPGA / CPU time |\n| --- | --- | --- | --- | --- | --- |\n'
 for c in comparisons:text+=f"| {c['fanout']} | {c['updates']} | {c['pattern']} | {c['fpga_compute_ns']/1000:.3f} | {c['cpu_median_ns']/1000:.3f} | {c['fpga_over_cpu']:.3f}x |\n"
 text+='\nThe hardware also performs an independent full-memory verification scan; that scan, cold clearing and the fixed 640-byte UART reply are excluded from this component comparison. FPGA inputs are generated on chip; CPU inputs are prepared before timing. Neither is an external input-bandwidth measurement. CPU methods include chunk-skipping incremental updates, full-bank recomputation, dense membership reduction, and shared-row packed updates. Prior revisions and candidate sources remain preserved. No general CPU or energy advantage follows.\n'
 (R/'CPU-COMPARISON.md').write_text(text)
 print(json.dumps({k:v for k,v in out.items() if k!='comparisons'},indent=2))
if __name__=='__main__':main()