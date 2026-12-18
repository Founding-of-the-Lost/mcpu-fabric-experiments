from pathlib import Path
import os
from concurrent.futures import ThreadPoolExecutor
import subprocess,json
r=Path(os.environ.get('MCPU_BUILD_ROOT','/opt/mcpu-context-v8'));src=(r/'rtl/fabric_engine.v').read_text();d=r/'tests/prefetch-mutants';d.mkdir(exist_ok=True);tool=Path('/root/.apio/packages/oss-cad-suite/bin')
variants={
 'wrong_next_row':('next_offset<=next_offset+step','next_offset<=next_offset'),
 'ignore_window':('window[bank]+((state==LOAD||state==PIPE)?row_offset:next_offset)','(state==LOAD?row_offset:next_offset)'),
 'prefetch_synthetic':('PREFETCH&&!flags_q[4]&&!flags_q[2]&&!flags_q[3]','PREFETCH&&!flags_q[4]'),
 'stale_capture':('held[i]<=memory_q[i];\n   memory_valid','held[i]<=held[i];\n   memory_valid'),
 'pipeline_disabled':('wire prefetch_issue=state==EVAL && prefetch_mode && remaining>1;',"wire prefetch_issue=1'b0;"),
}
variants['read_overwrites_pending_q'] = ('6:begin prefetch_valid<=0;state<=READ_WAIT;end','6:begin state<=READ_WAIT;end')
for name,(old,new) in variants.items():
 assert src.count(old)==1,(name,src.count(old))
def run_variant(item):
 name,(old,new)=item
 suite='prefetch_stop' if name in ['read_overwrites_pending_q','stale_capture'] else 'prefetch'
 p=d/(name+'.v');p.write_text(src.replace(old,new))
 subprocess.run([str(tool/'iverilog'),'-g2012','-s','tb_'+suite,'-o',str(d/name),str(p),str(r/('tests/tb_'+suite+'.sv'))],check=True,capture_output=True)
 run=subprocess.run([str(tool/'vvp'),str(d/name)],cwd=r/'tests',capture_output=True,text=True,timeout=90)
 output=run.stdout+run.stderr;(r/'logs'/('mutation-prefetch-'+name+'.log')).write_text(output)
 assert run.returncode!=0 and ('oracle mismatch' in output or 'no useful prefetch speedup' in output),(name,output[-1000:])
 return dict(name=name,detected=True,returncode=run.returncode)
with ThreadPoolExecutor(max_workers=3) as pool:
 results=list(pool.map(run_variant,variants.items()))
(r/'artifacts/prefetch-mutation-audit.json').write_text(json.dumps(results,indent=2)+'\n')
print('ALL6_PREFETCH_MUTANTS_DETECTED')
