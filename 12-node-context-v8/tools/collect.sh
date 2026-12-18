#!/usr/bin/env bash
set -euo pipefail
cd "${MCPU_BUILD_ROOT:-/opt/mcpu-context-v8}"
cp artifacts/* /mnt/c/Users/user/AppData/Local/Temp/mcpu-context-v8/artifacts/
cp logs/* /mnt/c/Users/user/AppData/Local/Temp/mcpu-context-v8/logs/
gzip -c bank.json > /mnt/c/Users/user/AppData/Local/Temp/mcpu-context-v8/artifacts/bank.json.gz
gzip -c bank.fasm > /mnt/c/Users/user/AppData/Local/Temp/mcpu-context-v8/artifacts/bank.fasm.gz
