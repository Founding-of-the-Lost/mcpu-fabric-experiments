#!/usr/bin/env bash
set -euo pipefail
mkdir -p /opt/mcpu-prefetch-v7/{rtl,tests,logs,artifacts}
cd /opt/mcpu-prefetch-v7
cp /mnt/c/Users/user/AppData/Local/Temp/mcpu-prefetch-v7/rtl/*.v rtl/
cp /mnt/c/Users/user/AppData/Local/Temp/mcpu-prefetch-v7/tests/*.sv /mnt/c/Users/user/AppData/Local/Temp/mcpu-prefetch-v7/tests/*.txt tests/
cp /mnt/c/Users/user/AppData/Local/Temp/mcpu-prefetch-v7/openxc7.xdc .
/root/.apio/packages/oss-cad-suite/bin/iverilog -g2012 -s tb_nodes -o sim_nodes rtl/fabric_engine.v tests/tb_nodes.sv
(cd tests; /root/.apio/packages/oss-cad-suite/bin/vvp ../sim_nodes) > logs/simulation.log 2>&1
tail -8 logs/simulation.log