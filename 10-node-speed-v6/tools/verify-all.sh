#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-speed-v6-final
cp /mnt/c/Users/user/AppData/Local/Temp/mcpu-speed-v6/tests/*.sv /mnt/c/Users/user/AppData/Local/Temp/mcpu-speed-v6/tests/*.txt tests/
OSS=/root/.apio/packages/oss-cad-suite/bin
for name in nodes legacy benchmark safety transport memory stress routing resume; do
 "$OSS/iverilog" -g2012 -s "tb_$name" -o "sim_$name" rtl/*.v "tests/tb_$name.sv"
 (cd tests; "$OSS/vvp" "../sim_$name") > "logs/test-$name.log" 2>&1
 tail -3 "logs/test-$name.log"
done