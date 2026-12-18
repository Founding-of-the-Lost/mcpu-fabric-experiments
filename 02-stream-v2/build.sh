#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-stream-v2
TOOLS=/root/.apio/packages/openxc7
OSS=/root/.apio/packages/oss-cad-suite
DB=/opt/mcpu-toolchain-source/prjxray-db/kintex7
"$OSS/bin/yosys" -p 'read_verilog mcpu_bank.v mcpu_uart.v mcpu_stream_top.v; synth_xilinx -flatten -abc9 -arch xc7 -top mcpu_stream_top; check -assert; write_json stream.json; stat' > synthesis.log 2>&1
"$TOOLS/bin/nextpnr-xilinx" --chipdb /opt/mcpu-build/xc7k325tffg676.bin --xdc openxc7.xdc --json stream.json --fasm stream.fasm --report routing.json --write routed.json --freq 50 --seed 1 > routing.log 2>&1
"$TOOLS/bin/fasm2frames" --part xc7k325tffg676-1 --db-root "$DB" stream.fasm > stream.frames 2> assembly.log
"$TOOLS/bin/xc7frames2bit" --part_file "$DB/xc7k325tffg676-1/part.yaml" --part_name xc7k325tffg676-1 --frm_file stream.frames --output_file mcpu_stream.bit >> assembly.log 2>&1
"$TOOLS/bin/bitread" --part_file "$DB/xc7k325tffg676-1/part.yaml" -o stream.bits -z -y mcpu_stream.bit > bitread.log 2>&1
sha256sum mcpu_bank.v mcpu_uart.v mcpu_stream_top.v openxc7.xdc stream.json stream.fasm mcpu_stream.bit > SHA256SUMS