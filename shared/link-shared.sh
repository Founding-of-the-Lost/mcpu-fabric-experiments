#!/usr/bin/env bash
# Copies the shared files back into each experiment folder, so each one
# builds the way it did originally. Run from the repository root:
#   bash shared/link-shared.sh
set -euo pipefail
cd "$(dirname "$0")/.."
put() { mkdir -p "$(dirname "$2")"; cp "$1" "$2"; echo "  $2"; }
put shared/rtl/mcpu_uart.v 01-counter-v1/mcpu_uart.v
put shared/constraints/openxc7.xdc 01-counter-v1/openxc7.xdc
put shared/rtl/mcpu_uart.v 02-stream-v2/mcpu_uart.v
put shared/constraints/openxc7.xdc 02-stream-v2/openxc7.xdc
put shared/rtl/mcpu_uart.v 03-onchip-v3/mcpu_uart.v
put shared/constraints/openxc7.xdc 03-onchip-v3/openxc7.xdc
put shared/host/serial.rs 04-incremental-ml-v1/host/src/serial.rs
put shared/constraints/openxc7.xdc 04-incremental-ml-v1/openxc7.xdc
put shared/rtl/mcpu_uart.v 04-incremental-ml-v1/rtl/mcpu_uart.v
put shared/host/serial.rs 05-grid-control-v1/host/src/serial.rs
put shared/constraints/openxc7.xdc 05-grid-control-v1/openxc7.xdc
put shared/rtl/mcpu_uart.v 05-grid-control-v1/rtl/mcpu_uart.v
put shared/host/serial.rs 06-banked-control-v2/host/src/serial.rs
put shared/constraints/openxc7.xdc 06-banked-control-v2/openxc7.xdc
put shared/rtl/mcpu_uart.v 06-banked-control-v2/rtl/mcpu_uart.v
put shared/host/serial.rs 07-dirty-control-v3/host/src/serial.rs
put shared/constraints/openxc7.xdc 07-dirty-control-v3/openxc7.xdc
put shared/rtl/mcpu_uart.v 07-dirty-control-v3/rtl/mcpu_uart.v
put shared/host/serial.rs 08-stream-control-v4/host/src/serial.rs
put shared/constraints/openxc7.xdc 08-stream-control-v4/openxc7.xdc
put shared/rtl/mcpu_uart.v 08-stream-control-v4/rtl/mcpu_uart.v
put shared/host/serial.rs 09-node-fabric-v5/host/src/serial.rs
put shared/constraints/openxc7.xdc 09-node-fabric-v5/openxc7.xdc
put shared/rtl/mcpu_uart.v 09-node-fabric-v5/rtl/mcpu_uart.v
put shared/host/serial.rs 10-node-speed-v6/host/src/serial.rs
put shared/constraints/openxc7.xdc 10-node-speed-v6/openxc7.xdc
put shared/rtl/mcpu_uart.v 10-node-speed-v6/rtl/mcpu_uart.v
put shared/host/serial.rs 11-node-prefetch-v7/host/src/serial.rs
put shared/constraints/openxc7.xdc 11-node-prefetch-v7/openxc7.xdc
put shared/rtl/mcpu_uart.v 11-node-prefetch-v7/rtl/mcpu_uart.v
put shared/host/serial.rs 12-node-context-v8/host/src/serial.rs
put shared/constraints/openxc7.xdc 12-node-context-v8/openxc7.xdc
put shared/rtl/mcpu_uart.v 12-node-context-v8/rtl/mcpu_uart.v
