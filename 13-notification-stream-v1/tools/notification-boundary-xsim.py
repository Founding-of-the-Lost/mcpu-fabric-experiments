from pathlib import Path
import shutil,subprocess,json,hashlib
S=Path(r'C:\Users\user\AppData\Local\Temp\mcpu-notification-stream-v1')
L=Path(r'\\wsl.localhost\Ubuntu\opt\mcpu-notification-stream-v1')
B=Path(r'C:\AMDDesignTools\2025.2\Vivado\bin')
results=[]
for depth in [2,64]:
 name=f'd{depth}-s3735928559';d=S/'xsim-sweep'/name;d.mkdir(parents=True,exist_ok=True)
 for f in ['tb.sv','notification-vectors.txt']:shutil.copy2(L/'tests/sweep'/name/f,d/f)
 for tool,args in [('xvlog',['-sv',str(S/'rtl/attention_fifo32.v'),str(d/'tb.sv')]),('xelab',['--timescale','1ns/1ps','tb_notification','-s','boundary_test']),('xsim',['boundary_test','-runall'])]:
  p=subprocess.run([str(B/(tool+'.bat')),*args],cwd=d,capture_output=True,text=True,timeout=180)
  text=p.stdout+p.stderr;(S/'logs'/f'xsim-{name}-{tool}.log').write_text(text)
  assert p.returncode==0 and 'FATAL' not in text and 'Fatal:' not in text and 'ERROR:' not in text,text[-2000:]
  if tool=='xsim':assert 'ALL_NOTIFICATION_FIFO_PASS' in text,text[-2000:]
 results.append(dict(depth=depth,seed=3735928559,passed=True));print('XSIM_BOUNDARY_PASS',depth,flush=True)
(S/'artifacts/XSIM-BOUNDARY.json').write_text(json.dumps(dict(scope='XSim simulation; no physical result',rtl_sha256=hashlib.sha256((S/'rtl/attention_fifo32.v').read_bytes()).hexdigest(),cases=results),indent=2))
D=Path(r'\\<NAS>\share\FPGA\notification-stream-v1')
for folder in ['tools','artifacts','logs']:
 for f in (L/folder).glob('*'):
  if f.is_file():shutil.copy2(f,S/folder/f.name)
 for f in (S/folder).glob('*'):
  if f.is_file():shutil.copy2(f,D/folder/f.name)
shutil.copy2(Path(__file__),D/'tools/notification-boundary-xsim.py')
print('PRESERVED_SWEEP_RESULTS')
