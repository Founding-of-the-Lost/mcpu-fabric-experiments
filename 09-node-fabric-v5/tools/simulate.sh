#!/usr/bin/env bash
set -euo pipefail
mkdir -p /opt/mcpu-node-v5-final/{rtl,tests,logs,artifacts}
cd /opt/mcpu-node-v5-final
cp /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/rtl/*.v rtl/
cp /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/tests/*.sv /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/tests/*.txt tests/
cp /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/openxc7.xdc .
/root/.apio/packages/oss-cad-suite/bin/iverilog -g2012 -s tb_nodes -o sim_nodes rtl/fabric_engine.v tests/tb_nodes.sv
cd tests
/root/.apio/packages/oss-cad-suite/bin/vvp ../sim_nodes > ../logs/simulation.log 2>&1
cat ../logs/simulation.log | tail -8