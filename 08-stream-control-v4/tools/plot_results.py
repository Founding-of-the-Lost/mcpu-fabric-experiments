"""Offline figures from audited JSON; no benchmark or hardware access."""
from pathlib import Path
import json
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
R=Path(__file__).resolve().parents[1]
s=json.loads((R/'artifacts/results.json').read_text());c=json.loads((R/'artifacts/cpu-comparison.json').read_text())
fig,ax=plt.subplots(figsize=(8,4),layout='constrained')
labels=['Compute','Compute + checker','Complete engine']
values=[max(x[k] for x in s['revision_comparisons']) for k in ['compute_ratio','checked_ratio','engine_ratio']]
b=ax.bar(labels,values,color=['#267c9e','#33a080','#779145']);ax.bar_label(b,fmt='%.3fx');ax.set_ylim(0,3.4);ax.set_ylabel('Largest v3 / v4 clock ratio in matched physical cases');ax.set_title('Same 50 MHz clock, exact outputs; maxima can be different cases')
ax.text(.5,-.19,'Complete engine includes clear, control and full verification; UART excluded.',transform=ax.transAxes,ha='center',fontsize=9)
fig.savefig(R/'artifacts/revision-speedup.svg');plt.close(fig)
fig,axes=plt.subplots(3,1,figsize=(10,9),layout='constrained')
labels=['1 update','32 updates','Sparse snapshot','Dense snapshot','Static snapshot','Zero snapshot','Repeated address','Peak / zero']
for ax,fan in zip(axes,[1,4,16]):
 rows=[x for x in c['comparisons'] if x['fanout']==fan]
 ax.bar([i-.18 for i in range(8)],[x['cpu_median_ns']/1000 for x in rows],.36,label='Best measured CPU candidate')
 ax.bar([i+.18 for i in range(8)],[x['fpga_compute_ns']/1000 for x in rows],.36,label='FPGA compute at nominal 50 MHz')
 ax.set_yscale('log');ax.set_xticks(range(8),labels,rotation=15,ha='right');ax.set_ylabel('Microseconds / trace');ax.set_title(f'Region fan-out {fan}');ax.legend(fontsize=8)
fig.suptitle('Matched component timings; setup, transfers and checker excluded')
fig.savefig(R/'artifacts/cpu-components.svg');plt.close(fig)
print('FIGURES_PASS')