from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import subprocess,json,time
r=Path('/opt/mcpu-context-v8-candidate11');pnr='/root/.apio/packages/openxc7/bin/nextpnr-xilinx'
def run(seed):
 d=r/'placements'/('seed'+str(seed));d.mkdir(parents=True,exist_ok=True);t=time.monotonic()
 with (d/'placement.log').open('w') as f:p=subprocess.run([pnr,'--chipdb','/opt/mcpu-build/xc7k325tffg676.bin','--xdc',str(r/'openxc7.xdc'),'--json',str(r/'bank.json'),'--no-route','--write','placed.json','--report','placement.json','--freq','50','--seed',str(seed)],cwd=d,stdout=f,stderr=subprocess.STDOUT,timeout=1200)
 clocks=json.loads((d/'placement.json').read_text())['fmax'] if (d/'placement.json').exists() else {};result=dict(seed=seed,returncode=p.returncode,seconds=time.monotonic()-t,clocks=clocks,scope='Placement estimate only; no routing or programming');(d/'RESULT.json').write_text(json.dumps(result,indent=2));print(json.dumps(result),flush=True);return result
with ThreadPoolExecutor(max_workers=2) as e:results=list(e.map(run,[3,5]))
(r/'artifacts/EXTRA-PLACEMENT-SCREENS.json').write_text(json.dumps(results,indent=2))
