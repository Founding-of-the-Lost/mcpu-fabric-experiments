#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-node-v5-final
cp artifacts/* /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/artifacts/
cp logs/* /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/logs/
gzip -c bank.json > /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/artifacts/bank.json.gz
gzip -c bank.fasm > /mnt/c/Users/user/AppData/Local/Temp/mcpu-node-v5/artifacts/bank.fasm.gz