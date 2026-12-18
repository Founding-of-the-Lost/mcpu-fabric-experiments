"""Negative controls: each syntactically valid hardware defect must fail the oracle suite."""
from pathlib import Path
import subprocess,json
r=Path('/opt/mcpu-node-v5-final');src=(r/'rtl/fabric_engine.v').read_text();d=r/'tests/mutations';d.mkdir(exist_ok=True)
mutations={
 'copy_bit_error':('1:operate=x;','1:operate=x^32\'d1;'),
 'missing_config_invalidation':('generation<=generation+1;active<=shadow_active;cache_valid<=0;done<=1;','generation<=generation+1;active<=shadow_active;cache_valid<=cache_valid;done<=1;'),
 'corrupted_output_mask':("fifo[wr]<={next_values,generation,epoch+32'd1,emit_mask};","fifo[wr]<={next_values,generation,epoch+32'd1,emit_mask}^592'd1;")}
results=[];tools=Path('/root/.apio/packages/oss-cad-suite/bin')
for name,(old,new) in mutations.items():
 assert src.count(old)==1,(name,src.count(old));p=d/f'{name}.v';p.write_text(src.replace(old,new))
 build=subprocess.run([str(tools/'iverilog'),'-g2012','-s','tb_nodes','-o',str(d/name),str(p),str(r/'tests/tb_nodes.sv')],capture_output=True,text=True)
 assert build.returncode==0,build.stderr
 run=subprocess.run([str(tools/'vvp'),str(d/name)],cwd=r/'tests',capture_output=True,text=True)
 out=run.stdout+run.stderr;(r/'logs'/f'mutation-{name}.log').write_text(out)
 assert run.returncode!=0 and 'mismatch fields=' in out,(name,out[-1000:])
 results.append(dict(name=name,detected=True,returncode=run.returncode))
(r/'artifacts/mutation-audit.json').write_text(json.dumps(results,indent=2)+'\n');print('ALL3_NEGATIVE_CONTROLS_DETECTED')