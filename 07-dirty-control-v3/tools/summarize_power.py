"""Offline CPU package-energy analysis; raw telemetry only, no hardware access."""
from pathlib import Path
import csv,hashlib,json,statistics
ROOT=Path(__file__).resolve().parents[1]
def main():
 records=[json.loads(s) for s in (ROOT/'power/cpu-energy.jsonl').read_text().splitlines()]
 assert records[0]['energy_units']=='picowatt-hours'
 phases=records[1:];assert len(phases)==14
 rows=[]
 for i,p in enumerate(phases):
  assert p['type']=='sample' and p['wall_seconds']>0
  expected=(p['energy_after_pwh']-p['energy_before_pwh'])*3.6e-9
  assert abs(expected-p['joules'])<1e-6
  assert abs(expected/p['wall_seconds']-p['average_package_watts'])<1e-6
  meter_seconds=(p['meter_time_after_ms']-p['meter_time_before_ms'])/1000
  assert abs(meter_seconds-p['wall_seconds'])<.1
  if p['scenario']=='idle':continue
  a,b=phases[i-1],phases[i+1]
  assert a['scenario']==b['scenario']=='idle' and a['trial']==p['trial']==b['trial']
  assert p['jobs']>0 and p['workload']['reset_included']
  baseline=(a['average_package_watts']+b['average_package_watts'])/2
  rows.append(dict(trial=p['trial'],scenario=p['scenario'],jobs=p['jobs'],wall_seconds=p['wall_seconds'],package_joules=p['joules'],
   package_watts=p['average_package_watts'],bracketing_idle_watts=baseline,
   total_package_mj_per_job=1000*p['joules']/p['jobs'],baseline_subtracted_mj_per_job=1000*(p['joules']-baseline*p['wall_seconds'])/p['jobs']))
 assert len(rows)==6
 summary=dict(scope='Software-exposed RAPL_Package0_PKG telemetry; not wall/board or per-thread power',
  measured_host_sha256=hashlib.sha256((ROOT/'artifacts/cpu-energy-measured-host.exe').read_bytes()).hexdigest(),
  load_package_watts_min=min(p['package_watts'] for p in rows),load_package_watts_max=max(p['package_watts'] for p in rows),
  idle_package_watts_min=min(p['average_package_watts'] for p in phases if p['scenario']=='idle'),
  idle_package_watts_max=max(p['average_package_watts'] for p in phases if p['scenario']=='idle'),rows=rows)
 (ROOT/'power/cpu-energy-summary.json').write_text(json.dumps(summary,indent=2)+'\n')
 with (ROOT/'power/cpu-energy-summary.csv').open('w',newline='') as f:
  w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
 text=f"""# CPU package-energy telemetry

Two trials of each native single-thread workload were bracketed by five-second idle intervals. Each workload loop ran ten seconds. The package counter reported {summary['load_package_watts_min']:.2f}–{summary['load_package_watts_max']:.2f} W during load phases and {summary['idle_package_watts_min']:.2f}–{summary['idle_package_watts_max']:.2f} W during idle phases.

| Workload | Trial | Jobs | Package W | Bracketing idle W | Total package mJ/job |
| --- | --- | --- | --- | --- | --- |
"""
 for p in rows:text+=f"| {p['scenario']} | {p['trial']} | {p['jobs']:,} | {p['package_watts']:.3f} | {p['bracketing_idle_watts']:.3f} | {p['total_package_mj_per_job']:.4f} |\n"
 text+='''
Dense and zero jobs each contain four complete 65,536-value frames. Addressed-update jobs contain eight frames of32updates/bank,32banks. Dense uses full-bank recomputation and retained-memory copying; zero uses unchanged-chunk skipping; updates use packed shared-row inputs. Bank-factorized region summaries and publication/trace state are included. Correctness is checked before and after sustained loops. Process launch, trace preparation, validation and resets are included in the energy phase; job count covers completed workload traces. This differs from earlier compute-only timing boundaries.

The native counter descriptions explicitly identify energy as picowatt-hours, average power as milliwatts and meter time as milliseconds. Conversion:1pWh=3.6e-9J. A second calculation using the same provider's PowerCounter/1000 agreed with energy-delta watts within0.2%; this checks conversion consistency, not electrical calibration; that check ran with background routing active and is not an isolated workload measurement. Raw cumulative values, timestamps and conversion calculations are preserved.

The FPGA router was paused during the energy sequence and resumed afterward; other simulation/implementation jobs were idle. Ordinary OS/background activity, unlocked CPU frequency/affinity, hybrid-core scheduling and sensor/model accuracy remain uncontrolled. Two repeats do not establish statistical confidence. The changing idle baseline prevents precise attribution to the one benchmark thread. Baseline-subtracted numbers remain in the CSV/JSON as exploratory estimates, not a claimed per-thread energy measurement.

These are software-exposed Intel package-energy telemetry values, not calibrated electrical measurements or whole-PC wall power. RAPL core/package domains overlap; only PKG is used, never their sum or _Total. FPGA-board current is unavailable, so no FPGA/CPU energy-efficiency ratio is supported. The rejected unplaced/vectorless FPGA estimate must not be substituted for a board-power measurement.
'''
 (ROOT/'CPU-ENERGY.md').write_text(text)
 try:
  import matplotlib;matplotlib.use('Agg')
  import matplotlib.pyplot as plt
  fig,ax=plt.subplots(figsize=(8,4),layout='constrained')
  names=['dense','zero','updates']
  for trial,offset in [(1,-.18),(2,.18)]:
   selected=[next(p for p in rows if p['trial']==trial and p['scenario']==name) for name in names]
   ax.bar([i+offset for i in range(3)],[p['package_watts'] for p in selected],width=.36,label=f'Trial {trial}')
  ax.axhspan(summary['idle_package_watts_min'],summary['idle_package_watts_max'],color='grey',alpha=.15,label='Observed idle range')
  ax.set_xticks(range(3),['Dense snapshots','Zero snapshots','Addressed updates']);ax.set_ylabel('Reported CPU package watts');ax.legend();ax.set_title('Single-thread workloads; software RAPL telemetry; not wall power')
  fig.savefig(ROOT/'power/cpu-package-watts.svg');plt.close(fig)
 except ImportError:pass
 print(json.dumps({k:v for k,v in summary.items() if k!='rows'},indent=2))
if __name__=='__main__':main()