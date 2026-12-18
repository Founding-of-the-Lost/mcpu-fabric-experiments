# 01 - Counter demo (v1)

The first MCPU test on the Kintex-7. Eight 32-bit lanes, each with 32 retained values, compare every new value with the last one and pass on only the changes. The FPGA makes its own synthetic data and sends back counters over UART.

**Result (on hardware, 2026-10-26):** counters matched the expected values exactly: 524,288 values in bypass mode, 512 with the full mask, 256 with a zero mask. That is a 1024x drop in logical updates for this synthetic pattern.

**Caveat:** synthetic data only. Counters, not data, come back. This says nothing about CPU speed or energy.

## Files
- `mcpu_bank.v` - the comparison bank (the core idea).
- `mcpu_uart_top.v` - UART board wrapper (the version that was built and run).
- `mcpu_top.v`, `build.tcl`, `simulate*.tcl`, `tb*.v`, `board.xdc` - the first plan, using AMD VIO debug IP and Vivado synthesis. It was never built (no synthesis licence), so the project moved to open tools.
- `build_openxc7.sh` - open-source build (Yosys + nextpnr-xilinx + prjxray).
- `run_uart.ps1` - Windows host test over the serial port.
- `artifacts/hardware-results.json`, `logs/` - results and simulation output.
- `OPENXC7.md`, `NOTES.md` - original lab notes.

Shared files (`mcpu_uart.v`, `openxc7.xdc`) live in `../shared/`. Run `bash shared/link-shared.sh` from the repo root before building.
