from pathlib import Path
import subprocess,json,time,hashlib,datetime
r=Path('/opt/mcpu-context-v8-candidate11');d=r/'routes/fresh-seed3';d.mkdir(parents=True,exist_ok=True)
source={str(p.relative_to(r)):hashlib.sha256(p.read_bytes()).hexdigest() for p in [r/'bank.json',r/'openxc7.xdc',*sorted((r/'rtl').glob('*.v'))]}
status=dict(phase='FRESH_FLOW_RUNNING',scope='Fresh mapped-netlist pack/place/route; bounded2hours; no programming',utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),inputs=source)
(r/'artifacts/FRESH-ROUTE.json').write_text(json.dumps(status,indent=2));start=time.monotonic();timeout=False
cmd=['/root/.apio/packages/openxc7/bin/nextpnr-xilinx','--chipdb','/opt/mcpu-build/xc7k325tffg676.bin','--xdc',str(r/'openxc7.xdc'),'--json',str(r/'bank.json'),'--freq','50','--seed','3','--router','router2','--fasm','bank.fasm','--report','routing.json']
with (d/'route.log').open('w') as f:
 p=subprocess.Popen(cmd,cwd=d,stdout=f,stderr=subprocess.STDOUT);(d/'PID').write_text(str(p.pid))
 try:p.wait(timeout=7200)
 except subprocess.TimeoutExpired:
  timeout=True;p.terminate()
  try:p.wait(timeout=10)
  except subprocess.TimeoutExpired:p.kill();p.wait()
assert all(hashlib.sha256((r/n).read_bytes()).hexdigest()==h for n,h in source.items())
clocks=json.loads((d/'routing.json').read_text()).get('fmax',{}) if (d/'routing.json').exists() else {}
status.update(phase='FRESH_FLOW_COMPLETE',returncode=p.returncode,timed_out=timeout,seconds=time.monotonic()-start,clocks=clocks,final_timing_pass=p.returncode==0 and bool(clocks) and all(x['constraint']>=50 and x['achieved']>=x['constraint'] for x in clocks.values()),route_log_sha256=hashlib.sha256((d/'route.log').read_bytes()).hexdigest())
(d/'RESULT.json').write_text(json.dumps(status,indent=2));(r/'artifacts/FRESH-ROUTE.json').write_text(json.dumps(status,indent=2));print(json.dumps(status,indent=2),flush=True)
