from pathlib import Path
import subprocess,json
r=Path('/opt/mcpu-context-v8-candidate11');s=(r/'rtl/fabric_engine.v').read_text();d=r/'tests/counter-mutants';d.mkdir(exist_ok=True);results=[]
for name,old,new in [('missing_skip_metadata','p_skips<=next_skips;','p_skips<=0;'),('misaligned_skip_metadata','if(nf[n][0]&&!semantic[n])next_skips','if(nf[n][0]&&!p_semantic3[n])next_skips')]:
 assert s.count(old)==1
 p=d/(name+'.v');p.write_text(s.replace(old,new))
 subprocess.run(['/root/.apio/packages/oss-cad-suite/bin/iverilog','-g2012','-s','tb_counter_transition','-o',str(d/name),str(p),str(r/'tests/tb_counter_transition.sv')],capture_output=True,check=True)
 run=subprocess.run(['/root/.apio/packages/oss-cad-suite/bin/vvp',str(d/name)],cwd=r/'tests',capture_output=True,text=True,timeout=120);text=run.stdout+run.stderr;(r/'logs'/('mutation-counter-'+name+'.log')).write_text(text)
 assert run.returncode!=0 and ('first transition' in text or 'resume transition' in text or 'metadata alignment' in text),(name,text[-1000:])
 results.append(dict(name=name,detected=True,returncode=run.returncode))
(r/'artifacts/counter-mutation-audit.json').write_text(json.dumps(results,indent=2));print('ALL2_COUNTER_METADATA_MUTANTS_DETECTED')
