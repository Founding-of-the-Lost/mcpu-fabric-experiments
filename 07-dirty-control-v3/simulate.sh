#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/tests"
OSS=/root/.apio/packages/oss-cad-suite
mkdir -p ../logs
for test in bank bank_transport lanes; do
 "$OSS/bin/iverilog" -g2012 -s "tb_$test" -o "../sim_$test" ../rtl/bank_engine.v ../rtl/bank_top.v ../rtl/mcpu_uart.v "tb_$test.sv"
 "$OSS/bin/vvp" "../sim_$test" > "../logs/simulation-$test.log"
done
grep 'ALL_BANK_FIXTURES_PASS commands=634 engine=633' ../logs/simulation-bank.log
grep 'ALL_BANK_TRANSPORT_PASS transactions=14' ../logs/simulation-bank_transport.log
grep ALL_LANE_MEMORY_PASS ../logs/simulation-lanes.log