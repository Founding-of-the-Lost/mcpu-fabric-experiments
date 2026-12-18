from pathlib import Path
import json
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
r=Path(__file__).resolve().parents[1];a=json.loads((r/'artifacts/results.json').read_text());dense=a['dense_memory_runs'][0];mem=next(x for x in a['cases']if x['name']=='sparse_memory'and x['ticks']==2048)
fig,axes=plt.subplots(1,2,figsize=(9,3.5))
for ax,label,old,new in [(axes[0],'64 changing rows / all 32 banks',dense['v6_cycles'],dense['cycles']),(axes[1],'2,048-row sparse-memory benchmark',mem['v6_cycles'],mem['v7_cycles'])]:
 values=[old*.02,new*.02];bars=ax.barh(['V6','V7'],values,color=['#64748b','#0f766e']);ax.invert_yaxis();ax.set_xlabel('Kernel time (microseconds)');ax.set_title(label,fontsize=10);ax.set_xlim(0,max(values)*1.28)
 for bar,value in zip(bars,values):ax.text(value+max(values)*.025,bar.get_y()+bar.get_height()/2,f'{value:.2f}',va='center',fontsize=10)
 ax.spines[['top','right']].set_visible(False)
fig.suptitle('Measured FPGA memory-preparation improvement',fontsize=13)
fig.text(.5,.01,'Nominal 50 MHz; same functional outputs. UART, loading and configuration excluded.',ha='center',fontsize=9)
fig.tight_layout(rect=(0,.07,1,.93))
for ext in ['svg','png','pdf']:fig.savefig(r/('artifacts/memory-speedup.'+ext),dpi=180)
print('MEASURED_MEMORY_PLOTS_WRITTEN')