set -eu
mkdir -p /opt/mcpu-grid-v1-compact/vendor-export
cd /opt/mcpu-grid-v1-compact/vendor-export
/root/.apio/packages/oss-cad-suite/bin/yosys -p 'read_json ../grid.json; delete t:$scopeinfo; check -assert; write_edif grid_top.edf; stat' > export.log 2>&1
sha256sum ../grid.json grid_top.edf > SHA256SUMS
cp grid_top.edf /mnt/c/Users/user/AppData/Local/Temp/mcpu-grid-v1/vivado-implementation/grid_top.edf