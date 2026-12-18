#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-prefetch-v7
cp /mnt/c/Users/user/AppData/Local/Temp/mcpu-prefetch-v7/tests/*.sv /mnt/c/Users/user/AppData/Local/Temp/mcpu-prefetch-v7/tests/*.txt tests/
OSS=/root/.apio/packages/oss-cad-suite/bin
for name in nodes legacy bounded safety transport memory stress routing resume prefetch prefetch_stress prefetch_stop; do
 "$OSS/iverilog" -g2012 -s "tb_$name" -o "sim_$name" rtl/*.v "tests/tb_$name.sv"
 (cd tests; "$OSS/vvp" "../sim_$name") > "logs/test-$name.log" 2>&1
 tail -3 "logs/test-$name.log"
done