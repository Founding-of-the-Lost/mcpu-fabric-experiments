#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/mutations"
export PATH=/root/.apio/packages/oss-cad-suite/bin:$PATH
failed=0
for name in first_publication masked_history stall_overwrite ignored_high_bit ignored_reset; do
 mkdir -p "$name"
 yosys -p "read_verilog -formal $name.v; prep -top mcpu_bank; async2sync; dffunmap; write_smt2 -wires $name/design.smt2" > "$name/prepare.log" 2>&1
 set +e
 timeout 90 yosys-smtbmc -s z3 -t 5 --noprogress --dump-vcd "$name/counterexample.vcd" "$name/design.smt2" > "$name/result.log" 2>&1
 result=$?
 set -e
 if [[ $result -eq 1 ]] && grep -q 'Status: FAILED' "$name/result.log"; then
  printf 'KILLED %s with actual assertion counterexample\n' "$name"
 else
  printf 'INCONCLUSIVE %s exit=%s\n' "$name" "$result"
  failed=1
 fi
done
exit "$failed"