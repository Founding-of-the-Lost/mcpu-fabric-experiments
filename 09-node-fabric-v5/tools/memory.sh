#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-node-v5-final
cp /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/tests/tb_memory.sv tests/
/root/.apio/packages/oss-cad-suite/bin/iverilog -g2012 -s tb_memory -o sim_memory rtl/fabric_engine.v tests/tb_memory.sv
/root/.apio/packages/oss-cad-suite/bin/vvp sim_memory > logs/memory.log 2>&1
tail -3 logs/memory.log