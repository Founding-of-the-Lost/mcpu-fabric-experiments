# 06 - Bank-parallel control (v2)

Same idea as the grid, but memory is split into 32 independent banks (2048 x 16 bits each, 128 KiB total). Every bank keeps its own statistics, and all 32 can take a value every three clocks. Regions are unions of whole banks.

**Result (on hardware):** 42.33x fewer compute cycles than v1 on five equivalent workloads. All physical runs matched the Rust reference.

**Caveat:** the PC won 23 of 24 matched cases. The single FPGA "win" was about 2.5%, which is near parity.

## Files
- `rtl/`, `tests/` (fixtures left out), `host/`, `build.sh`, `simulate.sh`, `program_banked.tcl`.
- `alternatives/` - CPU method variants and a two-cycle design that failed timing.
- `tools/` - result summarizer and v1 comparison.
- `RESULTS.md`, `V1-COMPARISON.md`, `artifacts/`, `logs/` - results (raw logs over 500 KB are cut to excerpts).
- `NOTES.md`, `WORKING.md` - original lab notes.

Uses `../shared/`.
