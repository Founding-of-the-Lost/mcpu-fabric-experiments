# 02 - Full-data stream (v2)

The host sends real data over UART. The FPGA compares it with retained state and returns the actual changed addresses, lanes and values. A Rust host checks every reply against its own model.

**Result (on hardware):** 406 requests and 100,848 input values matched the reference exactly. 65,536 sparse inputs reduced to 263 outputs. The comparison bank was also formally proven (SymbiYosys), and 5 deliberate mutations were caught.

**Caveat:** UART is far slower end to end than just doing it on the CPU. This proves correctness, not speed.

## Files
- `mcpu_bank.v`, `mcpu_stream_top.v` - RTL. `tb_stream.sv` - testbench.
- `build.sh`, `program_stream.tcl` - open-source build and volatile JTAG load.
- `host/` - Rust host client and audit tool.
- `audit/` - formal proofs, mutation tests, UART timing check, audit report (`audit/REPORT.md`).
- `artifacts/`, `logs/` - results.
- `NOTES.md` - original lab notes.

Uses `../shared/` (UART, constraints).
