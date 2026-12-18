#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-ml-v1/model
TOOLS=/root/.apio/packages/openxc7
OSS=/root/.apio/packages/oss-cad-suite
DB=/opt/mcpu-toolchain-source/prjxray-db/kintex7
"$OSS/bin/yosys" -p 'read_verilog -sv ../rtl/ml_engine.v ../rtl/mcpu_uart.v ../rtl/ml_top.v; synth_xilinx -flatten -abc9 -arch xc7 -top ml_top; check -assert; write_json ../ml.json; stat' > ../synthesis.log 2>&1
cd ..
"$TOOLS/bin/nextpnr-xilinx" --chipdb /opt/mcpu-build/xc7k325tffg676.bin --xdc openxc7.xdc --json ml.json --fasm ml.fasm --report routing.json --freq 50 --seed 1 > routing.log 2>&1
python3 - <<'PY'
import json
clocks=json.load(open('routing.json'))['fmax']
assert clocks, 'missing clocks'
for name,timing in clocks.items():
    assert timing['constraint']>=50 and timing['achieved']>=timing['constraint'],(name,timing)
print('TIMING_GATE_PASS',clocks)
PY
"$TOOLS/bin/fasm2frames" --part xc7k325tffg676-1 --db-root "$DB" ml.fasm > ml.frames 2> assembly.log
"$TOOLS/bin/xc7frames2bit" --part_file "$DB/xc7k325tffg676-1/part.yaml" --part_name xc7k325tffg676-1 --frm_file ml.frames --output_file mcpu_ml.bit >> assembly.log 2>&1
"$TOOLS/bin/bitread" --part_file "$DB/xc7k325tffg676-1/part.yaml" -o ml.bits -z -y mcpu_ml.bit > bitread.log 2>&1
sha256sum rtl/*.v model/*.hex model/config.vh openxc7.xdc ml.json ml.fasm mcpu_ml.bit > SHA256SUMS