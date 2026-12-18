#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-node-v5-final
cp /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/tests/max-ticks.mcpu.txt /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/tests/tb_stress.sv tests/
/root/.apio/packages/oss-cad-suite/bin/iverilog -g2012 -s tb_stress -o sim_stress rtl/fabric_engine.v tests/tb_stress.sv
cd tests
/root/.apio/packages/oss-cad-suite/bin/vvp ../sim_stress > ../logs/stress.log 2>&1
tail -5 ../logs/stress.log