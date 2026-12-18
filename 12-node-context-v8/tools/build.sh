#!/usr/bin/env bash
set -euo pipefail
cd "${MCPU_BUILD_ROOT:-/opt/mcpu-context-v8}"
OSS=/root/.apio/packages/oss-cad-suite
TOOLS=/root/.apio/packages/openxc7
DB=/opt/mcpu-toolchain-source/prjxray-db/kintex7
"$OSS/bin/yosys" -p 'read_verilog -sv rtl/fabric_engine.v rtl/mcpu_uart.v rtl/bank_top.v; synth_xilinx -flatten -abc9 -arch xc7 -top bank_top; check -assert; write_json bank.json; stat' > logs/synthesis.log 2>&1
sha256sum rtl/*.v openxc7.xdc bank.json > artifacts/NETLIST-SHA256SUMS
"$TOOLS/bin/nextpnr-xilinx" --chipdb /opt/mcpu-build/xc7k325tffg676.bin --xdc openxc7.xdc --json bank.json --fasm bank.fasm --report routing.json --freq 50 --seed 2 --router router2 > logs/pnr.log 2>&1
python3 - <<'PY'
import json
clocks=json.load(open('routing.json'))['fmax']
assert clocks
for name,t in clocks.items():
 assert t['constraint']>=50 and t['achieved']>=t['constraint'],(name,t)
print('TIMING_GATE_PASS',clocks)
PY
"$TOOLS/bin/fasm2frames" --part xc7k325tffg676-1 --db-root "$DB" bank.fasm > bank.frames 2> logs/assembly.log
"$TOOLS/bin/xc7frames2bit" --part_file "$DB/xc7k325tffg676-1/part.yaml" --part_name xc7k325tffg676-1 --frm_file bank.frames --output_file artifacts/mcpu_banked.bit >> logs/assembly.log 2>&1
"$TOOLS/bin/bitread" --part_file "$DB/xc7k325tffg676-1/part.yaml" -o bank.bits -z -y artifacts/mcpu_banked.bit > logs/bitread.log 2>&1
sha256sum rtl/*.v openxc7.xdc bank.json bank.fasm artifacts/mcpu_banked.bit > artifacts/BUILD-SHA256SUMS
cp routing.json artifacts/routing.json