#!/usr/bin/env bash
set -euo pipefail
# Run from a Linux copy of this directory. Actual full eight-lane/32-address defaults.
cd "$(dirname "$0")"
export PATH=/root/.apio/packages/oss-cad-suite/bin:$PATH
yosys -p 'read_verilog -formal bank_formal.v; prep -top mcpu_bank; async2sync; dffunmap; write_smt2 -wires proof.smt2' > prepare.log 2>&1
timeout 120 yosys-smtbmc -s z3 -t 3 --presat --noprogress proof.smt2 > base.log 2>&1
timeout 120 yosys-smtbmc -s z3 -i -t 4 --noprogress proof.smt2 > smt-induction.log 2>&1
timeout 120 yosys-smtbmc -s z3 -c -t 6 --noprogress --dump-vcd cover-witness.vcd proof.smt2 > cover.log 2>&1