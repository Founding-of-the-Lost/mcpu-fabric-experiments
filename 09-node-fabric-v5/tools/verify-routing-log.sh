#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-node-v5/tests
/root/.apio/packages/oss-cad-suite/bin/vvp ../sim_routing > ../logs/test-routing.log 2>&1
tail -3 ../logs/test-routing.log