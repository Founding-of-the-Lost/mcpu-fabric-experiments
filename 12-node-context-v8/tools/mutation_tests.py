"""Deliberately unsafe scheduler variants must fail the functional oracle; no hardware access."""
from pathlib import Path
import os
import re,subprocess,json
r=Path(os.environ.get('MCPU_BUILD_ROOT','/opt/mcpu-context-v8'));src=(r/'rtl/fabric_engine.v').read_text();d=r/'tests/mutations';d.mkdir(exist_ok=True);tool=Path('/root/.apio/packages/oss-cad-suite/bin')
variants={}
def change(name,old,new,suite='safety'):
 assert src.count(old)==1,(name,src.count(old));variants[name]=(src.replace(old,new),suite)
change('write_without_invalidation','5:begin prefetch_valid<=0;memory_valid<=0;quiescent<=0;done<=1;','5:begin done<=1;')
change('ignore_temporal_dependencies','&&!temporal','')
match=re.search(r'&&\(is_no_work\|\|\(next_values==\{[^}]+\}\)\)',src);assert match
variants['assume_all_outputs_stable']=(src[:match.start()]+"&&1'b1"+src[match.end():],'safety')
change('reuse_synthetic_values_as_memory','wire fast_memory=!flags_q[4]&&!flags_q[2]&&!flags_q[3];','wire fast_memory=!flags_q[4];')
change('commit_without_source_invalidation','enabled_count<=shadow_enabled_count;prefetch_valid<=0;memory_valid<=0;quiescent<=0;cache_valid<=0;','enabled_count<=shadow_enabled_count;cache_valid<=0;','nodes')
variants['ignore_step_and_cursor_guard']=(src.replace('&&step==0','').replace('&&quiet_offset==row_offset',''),'safety')
results=[]
for name,(source,suite)in variants.items():
 p=d/f'{name}.v';p.write_text(source);build=subprocess.run([str(tool/'iverilog'),'-g2012','-s',f'tb_{suite}','-o',str(d/name),str(p),str(r/f'tests/tb_{suite}.sv')],capture_output=True,text=True);assert build.returncode==0,build.stderr
 run=subprocess.run([str(tool/'vvp'),str(d/name)],cwd=r/'tests',capture_output=True,text=True,timeout=60);output=run.stdout+run.stderr;(r/'logs'/f'mutation-{name}.log').write_text(output);assert run.returncode!=0 and 'mismatch fields=' in output,(name,output[-1000:]);results.append(dict(name=name,detected=True,returncode=run.returncode))
(r/'artifacts/mutation-audit.json').write_text(json.dumps(results,indent=2)+'\n');print('ALL6_UNSAFE_SCHEDULERS_DETECTED')