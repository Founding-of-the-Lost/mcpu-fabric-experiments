#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-ml-v1/model
OSS=/root/.apio/packages/oss-cad-suite
for test in ml transport faults; do
  "$OSS/bin/iverilog" -g2012 -s "tb_$test" -o "../sim_$test" ../rtl/ml_engine.v ../rtl/mcpu_uart.v ../rtl/ml_top.v "../tests/tb_$test.sv"
  "$OSS/bin/vvp" "../sim_$test" > "../simulation-$test.log"
done
grep ALL_SCENARIOS_PASS ../simulation-ml.log
grep TRANSPORT_PASS ../simulation-transport.log
grep ALL_FAULT_TESTS_PASS ../simulation-faults.log