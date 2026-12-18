#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
MCPU_OPENXC7=${MCPU_OPENXC7:-/root/.apio/packages/openxc7}
MCPU_OSS=${MCPU_OSS:-/root/.apio/packages/oss-cad-suite}
MCPU_DB=${MCPU_DB:-/opt/mcpu-toolchain-source/prjxray-db}
MCPU_META=${MCPU_META:-/opt/mcpu-toolchain-source/nextpnr-xilinx-meta}
PART=xc7k325tffg676-1
export PATH="$MCPU_OPENXC7/bin:$MCPU_OSS/bin:$PATH"
if [[ ! -f xc7k325tffg676.bin ]]; then
 tabbypy3 "$MCPU_OPENXC7/share/nextpnr/python/bbaexport.py" --device "$PART" --xray "$MCPU_DB/kintex7" --metadata "$MCPU_META/kintex7" --bba xc7k325tffg676.bba > chipdb.log 2>&1
 bbasm -l xc7k325tffg676.bba xc7k325tffg676.bin >> chipdb.log 2>&1
fi
yosys -p 'read_verilog mcpu_bank.v mcpu_uart.v mcpu_uart_top.v; synth_xilinx -flatten -abc9 -arch xc7 -top mcpu_uart_top; check -assert; write_json mcpu.json; stat' > synthesis.log 2>&1
nextpnr-xilinx --chipdb xc7k325tffg676.bin --xdc openxc7.xdc --json mcpu.json --fasm mcpu.fasm --report routing.json --write routed.json --freq 50 --seed 1 > routing.log 2>&1
fasm2frames --part "$PART" --db-root "$MCPU_DB/kintex7" mcpu.fasm > mcpu.frames 2> assembly.log
xc7frames2bit --part_file "$MCPU_DB/kintex7/$PART/part.yaml" --part_name "$PART" --frm_file mcpu.frames --output_file mcpu_uart.bit >> assembly.log 2>&1
sha256sum mcpu_bank.v mcpu_uart.v mcpu_uart_top.v openxc7.xdc mcpu.json mcpu.fasm mcpu.frames mcpu_uart.bit > SHA256SUMS