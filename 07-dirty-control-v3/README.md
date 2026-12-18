# 07 - Dirty-state control (v3) and power study

Adds a dirty bit per bank. At each publish step, only banks that really changed update their regions. Clean banks are skipped. RAM read ports and registers use clock enables.

**Result (on hardware):** 692 requests, 112 runs, 1,006 frames, all normal runs exact. Compute was up to 1.49x faster than full rebuild on the same chip, and up to 145x fewer RAM read enables for sparse masks.

**Power study:** no FPGA watts were measured; the board has no current sensor we could find. XADC gave temperature and voltages only. A Vivado vectorless power estimate (0.278 W) was rejected as unreliable. CPU package energy (Windows RAPL counters) was measured for the CPU version of the workload: 4.2-5.6 W under load. No efficiency comparison can be made. See `POWER-INVESTIGATION.md`, `CPU-ENERGY.md` and `power/`.

**Caveat:** fewer enables do not prove lower power. No energy claim.

## Files
- `rtl/`, `tests/` (fixtures left out), `host/`, `build.sh`, `simulate.sh`, `program_dirty.tcl`.
- `alternatives/failed-direct-dispatch/` - a variant that failed timing.
- `power/` - XADC readings, CPU energy samples and scripts. Vivado power reports and the EDIF netlist are left out.
- `RESULTS.md`, `artifacts/`, `logs/` - results.
- `NOTES.md`, `WORKING.md` - original lab notes.

Uses `../shared/`.
