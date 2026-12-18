set -euo pipefail
cd /opt/mcpu-grid-v1-compact
TOOLS=/root/.apio/packages/openxc7
DB=/opt/mcpu-toolchain-source/prjxray-db/kintex7
"$TOOLS/bin/nextpnr-xilinx" --chipdb /opt/mcpu-build/xc7k325tffg676.bin --xdc openxc7.xdc --json grid.json --fasm grid-r2.fasm --report routing-r2.json --freq 50 --seed 2 --router router2 > routing-r2.log 2>&1
python3 - <<'PY'
import json
clocks=json.load(open('routing-r2.json'))['fmax'];assert clocks
for name,timing in clocks.items():assert timing['constraint']>=50 and timing['achieved']>=timing['constraint'],(name,timing)
print('TIMING_GATE_PASS',clocks)
PY
"$TOOLS/bin/fasm2frames" --part xc7k325tffg676-1 --db-root "$DB" grid-r2.fasm > grid-r2.frames 2> assembly-r2.log
"$TOOLS/bin/xc7frames2bit" --part_file "$DB/xc7k325tffg676-1/part.yaml" --part_name xc7k325tffg676-1 --frm_file grid-r2.frames --output_file mcpu_grid_r2.bit >> assembly-r2.log 2>&1
"$TOOLS/bin/bitread" --part_file "$DB/xc7k325tffg676-1/part.yaml" -o grid-r2.bits -z -y mcpu_grid_r2.bit > bitread-r2.log 2>&1
sha256sum rtl/*.v openxc7.xdc grid.json grid-r2.fasm mcpu_grid_r2.bit > SHA256SUMS-r2