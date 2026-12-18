from pathlib import Path
import shutil,subprocess,json,hashlib
s=Path('/mnt/c/Users/user/AppData/Local/Temp/mcpu-context-v8');r=Path('/opt/mcpu-context-v8-candidate11');assert r.exists()
for name in ('rtl','logs','artifacts'):(r/name).mkdir(exist_ok=True)
for p in (s/'candidate11/rtl').glob('*.v'):shutil.copy2(p,r/'rtl'/p.name)
shutil.copy2(s/'openxc7.xdc',r/'openxc7.xdc')
y='/root/.apio/packages/oss-cad-suite/bin/yosys';pnr='/root/.apio/packages/openxc7/bin/nextpnr-xilinx'
with (r/'logs/synthesis.log').open('w') as f:
 subprocess.run([y,'-p','read_verilog -sv rtl/fabric_engine.v rtl/mcpu_uart.v rtl/bank_top.v; synth_xilinx -flatten -abc9 -arch xc7 -top bank_top; check -assert; write_json bank.json; stat'],cwd=r,stdout=f,stderr=subprocess.STDOUT,check=True)
(r/'artifacts/SYNTHESIS-SHA256.json').write_text(json.dumps({name:hashlib.sha256((r/name).read_bytes()).hexdigest() for name in ['rtl/fabric_engine.v','rtl/mcpu_uart.v','rtl/bank_top.v','openxc7.xdc','bank.json']},indent=2)+'\n')
with (r/'logs/placement-only.log').open('w') as f:
 p=subprocess.run([pnr,'--chipdb','/opt/mcpu-build/xc7k325tffg676.bin','--xdc','openxc7.xdc','--json','bank.json','--no-route','--write','placed.json','--report','placement-only.json','--freq','50','--seed','2'],cwd=r,stdout=f,stderr=subprocess.STDOUT)
print('C11_PLACEMENT_ONLY_FINISHED',p.returncode,'NOT_FINAL_TIMING; NO_BITSTREAM',flush=True)