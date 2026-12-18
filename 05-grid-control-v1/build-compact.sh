#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-grid-v1-compact
OSS=/root/.apio/packages/oss-cad-suite
TOOLS=/root/.apio/packages/openxc7
DB=/opt/mcpu-toolchain-source/prjxray-db/kintex7
"$OSS/bin/yosys" -p 'read_verilog -sv rtl/grid_ram.v rtl/grid_engine.v rtl/mcpu_uart.v rtl/grid_top.v; synth_xilinx -flatten -abc9 -arch xc7 -top grid_top; check -assert; write_json grid.json; write_edif grid.edf; stat' > synthesis.log 2>&1
"$TOOLS/bin/nextpnr-xilinx" --chipdb /opt/mcpu-build/xc7k325tffg676.bin --xdc openxc7.xdc --json grid.json --fasm grid.fasm --report routing.json --freq 50 --seed 1 --router router1 > routing.log 2>&1
python3 - <<'PY'
import json
clocks=json.load(open('routing.json'))['fmax']
assert clocks
for name,timing in clocks.items():
    assert timing['constraint']>=50 and timing['achieved']>=timing['constraint'],(name,timing)
print('TIMING_GATE_PASS',clocks)
PY
"$TOOLS/bin/fasm2frames" --part xc7k325tffg676-1 --db-root "$DB" grid.fasm > grid.frames 2> assembly.log
"$TOOLS/bin/xc7frames2bit" --part_file "$DB/xc7k325tffg676-1/part.yaml" --part_name xc7k325tffg676-1 --frm_file grid.frames --output_file mcpu_grid.bit >> assembly.log 2>&1
"$TOOLS/bin/bitread" --part_file "$DB/xc7k325tffg676-1/part.yaml" -o grid.bits -z -y mcpu_grid.bit > bitread.log 2>&1
sha256sum rtl/*.v openxc7.xdc grid.json grid.fasm mcpu_grid.bit > SHA256SUMS