#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/tests"
OSS=/root/.apio/packages/oss-cad-suite
for test in grid grid_transport grid_ram; do
 "$OSS/bin/iverilog" -g2012 -s "tb_$test" -o "../sim_$test" ../rtl/grid_ram.v ../rtl/grid_engine.v ../rtl/mcpu_uart.v ../rtl/grid_top.v "tb_$test.sv"
 "$OSS/bin/vvp" -i "../sim_$test" > "../simulation-$test.log"
done
grep ALL_GRID_FIXTURES_PASS ../simulation-grid.log
grep ALL_GRID_TRANSPORT_PASS ../simulation-grid_transport.log
grep ALL_GRID_RAM_PASS ../simulation-grid_ram.log