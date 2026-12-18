#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-prefetch-v7
cp artifacts/* /mnt/c/Users/user/AppData/Local/Temp/mcpu-prefetch-v7/artifacts/
cp logs/* /mnt/c/Users/user/AppData/Local/Temp/mcpu-prefetch-v7/logs/
gzip -c bank.json > /mnt/c/Users/user/AppData/Local/Temp/mcpu-prefetch-v7/artifacts/bank.json.gz
gzip -c bank.fasm > /mnt/c/Users/user/AppData/Local/Temp/mcpu-prefetch-v7/artifacts/bank.fasm.gz
