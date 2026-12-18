from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import subprocess,os
r=Path('/opt/mcpu-context-v8-candidate11');env=dict(os.environ,MCPU_BUILD_ROOT=str(r))
def run(name):
 p=subprocess.run(['python3',str(r/'tools'/name)],env=env,capture_output=True,text=True,timeout=1500)
 (r/'logs'/('controller-'+name+'.log')).write_text(p.stdout+p.stderr)
 assert p.returncode==0,(name,p.stdout[-1000:],p.stderr[-1000:])
 print('MUTATION_CAMPAIGN_PASS',name,flush=True)
with ThreadPoolExecutor(max_workers=3) as e:list(e.map(run,['mutation_tests.py','prefetch_mutations.py','context_mutations.py']))
