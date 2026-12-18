# 03 - On-chip pipeline (v3)

UART is taken out of the measured path. The FPGA makes the workload, filters it with the comparison bank, feeds a cached serial worker and checks its own result. Two modes use the same worker: "cached baseline" (all values reach the worker) and "parallel prefilter" (only changed values reach it).

**Result (on hardware):** 42 workloads passed. Sparse cases used about 18x fewer worker cycles with the prefilter than without.

**Caveat:** synthetic on-chip numbers. Not a CPU, energy or storage result. The gain shrinks as data gets denser.

## Files
- `mcpu_bank.v`, `mcpu_onchip_top.v`, `tb_onchip.sv` - RTL and testbench.
- `formal/` - SymbiYosys proof of the bank.
- `build.sh`, `program_onchip.tcl`, `fixtures.txt`.
- `host/` - Rust host (`main.rs`, `onchip.rs`, `audit.rs`).
- `artifacts/` - `hardware-results.json`, `paired-results.json`, `cases.jsonl`.
- `NOTES.md` - original lab notes.

Uses `../shared/`.
