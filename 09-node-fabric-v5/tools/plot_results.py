"""Offline chart of audited controls; capture suppression is not a speedup."""
from pathlib import Path
import json
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
R=Path(__file__).resolve().parents[1];s=json.loads((R/'artifacts/results.json').read_text());rows=s['control_pairs'];labels=['Unchanged memory','Generated changes / 4 ticks','One generated source / tick'];x=range(3)
fig,axes=plt.subplots(2,1,figsize=(9,6),layout='constrained')
for ax,key,ylabel in [(axes[0],'captures','Scheduled candidate captures / tick (average)'),(axes[1],'cycles','Execution clocks / tick')]:
 if key=='captures':a=[r['filtered_evaluations']/r['ticks'] for r in rows];b=[r['full_evaluations']/r['ticks'] for r in rows];ax.set_yscale('log')
 else:a=[r['same_cycles']/r['ticks'] for r in rows];b=a.copy();ax.set_ylim(0,8)
 ax.bar([i-.18 for i in x],a,.36,label='Relevance filtering',color='#227f9b');ax.bar([i+.18 for i in x],b,.36,label='Full evaluation control',color='#d08b35');ax.set_xticks(list(x),labels);ax.set_ylabel(ylabel);ax.legend(fontsize=8)
fig.suptitle('Same physical image and results: fewer captures, unchanged tick schedule')
fig.savefig(R/'artifacts/capture-controls.svg');plt.close(fig);print('CONTROL_FIGURE_PASS')