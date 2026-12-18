# shared

Files that were byte-identical in every experiment. They are kept once here.

- `rtl/mcpu_uart.v` - 115,200 baud 8N1 UART (RX and TX) for a 50 MHz clock.
- `constraints/openxc7.xdc` - the three pins used: 50 MHz clock G22, UART RX B20, UART TX C22 (all LVCMOS33).
- `host/serial.rs` - minimal Windows serial-port helper used by the Rust hosts.

Before building or running an experiment, copy them back into place:

    bash shared/link-shared.sh
