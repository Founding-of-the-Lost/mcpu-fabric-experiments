set -euo pipefail
export PATH=/root/.apio/packages/oss-cad-suite/bin:$PATH
mkdir -p /opt/mcpu-onchip-v3/formal
cd /opt/mcpu-onchip-v3/formal
cp /mnt/c/Users/user/AppData/Local/Temp/mcpu-onchip-v3/bank_formal.v .
yosys -p 'read_verilog -formal bank_formal.v; prep -top mcpu_bank; async2sync; dffunmap; write_smt2 -wires proof.smt2' > prepare.log 2>&1
timeout 120 yosys-smtbmc -s z3 -t 3 --presat --noprogress proof.smt2 > base.log 2>&1
timeout 120 yosys-smtbmc -s z3 -i -t 4 --noprogress proof.smt2 > induction.log 2>&1
timeout 120 yosys-smtbmc -s z3 -c -t 6 --noprogress proof.smt2 > cover.log 2>&1