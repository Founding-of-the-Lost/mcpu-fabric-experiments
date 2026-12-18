from pathlib import Path
import subprocess,json
r=Path('/opt/mcpu-context-v8-candidate11');s=(r/'rtl/fabric_engine.v').read_text();old='context_sources<=1;';assert s.count(old)==1
d=r/'tests/mode-mutants';d.mkdir(exist_ok=True);p=d/'missing_context_mode.v';p.write_text(s.replace(old,'context_sources<=0;'))
subprocess.run(['/root/.apio/packages/oss-cad-suite/bin/iverilog','-g2012','-s','tb_contexts','-o',str(r/'mode-mutant'),str(p),str(r/'tests/tb_contexts.sv')],check=True,capture_output=True)
run=subprocess.run(['/root/.apio/packages/oss-cad-suite/bin/vvp',str(r/'mode-mutant')],cwd=r/'tests',capture_output=True,text=True,timeout=120);text=run.stdout+run.stderr;(r/'logs/mutation-missing-context-mode.log').write_text(text)
assert run.returncode!=0 and 'mismatch fields=' in text,text[-1500:]
(r/'artifacts/mode-mutation-audit.json').write_text(json.dumps([dict(name='missing_context_mode_activation',detected=True,returncode=run.returncode)],indent=2));print('SOURCE_MODE_ACTIVATION_MUTANT_DETECTED')
