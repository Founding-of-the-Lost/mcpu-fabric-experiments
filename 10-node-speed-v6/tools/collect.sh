#!/usr/bin/env bash
set -euo pipefail
cd /opt/mcpu-speed-v6-final
if [ -f logs/test-benchmark-full-inconclusive.log ]; then mv logs/test-benchmark-full-inconclusive.log logs/test-benchmark-completed-copy.log; fi
cp artifacts/* /mnt/c/Users/user/AppData/Local/Temp/mcpu-speed-v6/artifacts/
cp logs/* /mnt/c/Users/user/AppData/Local/Temp/mcpu-speed-v6/logs/
gzip -c bank.json > /mnt/c/Users/user/AppData/Local/Temp/mcpu-speed-v6/artifacts/bank.json.gz
gzip -c bank.fasm > /mnt/c/Users/user/AppData/Local/Temp/mcpu-speed-v6/artifacts/bank.fasm.gz
tar -czf /mnt/c/Users/user/AppData/Local/Temp/mcpu-speed-v6/artifacts/failed-47mhz.tar.gz -C /opt/mcpu-speed-v6-failed47 .