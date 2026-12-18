#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-node-v5-final
cp /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/tests/transport.txt /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/tests/tb_transport.sv tests/
/root/.apio/packages/oss-cad-suite/bin/iverilog -g2012 -s tb_transport -o sim_transport rtl/*.v tests/tb_transport.sv
cd tests
/root/.apio/packages/oss-cad-suite/bin/vvp ../sim_transport > ../logs/transport.log 2>&1
tail -6 ../logs/transport.log