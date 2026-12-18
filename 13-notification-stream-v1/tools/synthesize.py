from pathlib import Path
import subprocess
r=Path('/opt/mcpu-notification-stream-v1')
with (r/'logs/synthesis.log').open('w') as f:
 p=subprocess.run(['/root/.apio/packages/oss-cad-suite/bin/yosys','-p','read_verilog -sv rtl/attention_fifo32.v; synth_xilinx -flatten -abc9 -arch xc7 -top attention_fifo32; check -assert; write_json mapped.json; stat'],cwd=r,stdout=f,stderr=subprocess.STDOUT)
raise SystemExit(p.returncode)
