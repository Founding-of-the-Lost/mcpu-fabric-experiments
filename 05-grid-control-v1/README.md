# 05 - Grid control (v1)

A 256x256 grid of 16-bit cells. The CPU sets up 16 regions over 256 tiles, with thresholds and report rules. The FPGA keeps running sums, sums of squares and counts per region, and updates them incrementally as cells change.

**Result (on hardware):** 1,478 command/reply records checked; 108 runs and 547 frames with zero checker errors; one deliberate fault was caught.

**Caveat:** an efficient Rust CPU version was **faster in all 24 matched cases** (FPGA took 4.3x to 859x longer). This version shows function, not speed.

## Files
- `rtl/` - grid engine, RAM, top. `alternatives/` and `logs/failed-bram-cascade/` - earlier designs that failed timing.
- `tests/` - testbenches. The big `fixtures.txt` is left out; the host regenerates it.
- `host/` - Rust host and CPU benchmark.
- `build.sh`, `build-compact.sh`, `simulate.sh`, `program_grid.tcl`, `implement_vivado.tcl` (unused Vivado path).
- `CONTRACT.md` - command contract. `RESULTS.md`, `artifacts/` - results.
- `NOTES.md`, `WORKING.md` - original lab notes.

Uses `../shared/`.
