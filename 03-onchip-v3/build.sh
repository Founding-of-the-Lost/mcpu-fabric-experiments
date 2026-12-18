#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-onchip-v3
TOOLS=/root/.apio/packages/openxc7
OSS=/root/.apio/packages/oss-cad-suite
DB=/opt/mcpu-toolchain-source/prjxray-db/kintex7
"$OSS/bin/yosys" -p 'read_verilog mcpu_bank.v mcpu_uart.v mcpu_onchip_top.v; synth_xilinx -flatten -abc9 -arch xc7 -top mcpu_onchip_top; check -assert; write_json onchip.json; stat' > synthesis.log 2>&1
"$TOOLS/bin/nextpnr-xilinx" --chipdb /opt/mcpu-build/xc7k325tffg676.bin --xdc openxc7.xdc --json onchip.json --fasm onchip.fasm --report routing.json --write routed.json --freq 50 --seed 1 > routing.log 2>&1
python3 - <<'PY'
import json
with open('routing.json') as f:
    clocks=json.load(f)['fmax']
assert clocks, 'No clocks in timing report'
for name,timing in clocks.items():
    assert timing['constraint'] >= 50, ('wrong clock target',name,timing)
    assert timing['achieved'] >= timing['constraint'], ('timing failed',name,timing)
print('TIMING_GATE_PASS', clocks)
PY
"$TOOLS/bin/fasm2frames" --part xc7k325tffg676-1 --db-root "$DB" onchip.fasm > onchip.frames 2> assembly.log
"$TOOLS/bin/xc7frames2bit" --part_file "$DB/xc7k325tffg676-1/part.yaml" --part_name xc7k325tffg676-1 --frm_file onchip.frames --output_file mcpu_onchip.bit >> assembly.log 2>&1
"$TOOLS/bin/bitread" --part_file "$DB/xc7k325tffg676-1/part.yaml" -o onchip.bits -z -y mcpu_onchip.bit > bitread.log 2>&1
sha256sum mcpu_bank.v mcpu_uart.v mcpu_onchip_top.v openxc7.xdc onchip.json onchip.fasm mcpu_onchip.bit > SHA256SUMS