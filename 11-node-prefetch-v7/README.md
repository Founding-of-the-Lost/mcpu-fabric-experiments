# 11 - Node prefetch (v7)

Overlaps the next row's memory reads with the current row's processing.

**Result (on hardware):** **1.488x faster** dense 32-bank processing and **1.665x faster** 2,048-row sparse-memory processing than v6. The lossless client returned 100 correct frames in 402 kernel clocks instead of 600. All 19 benchmark cases were the same or faster. 18,953 v7 request/reply pairs recorded; 12 deliberate unsafe mutations caught. Routed at 58.24 MHz.

**Caveat:** partial pipelining (4 clocks per row, not 1). These are internal FPGA gains. Whole-application CPU benefit and power were not measured.

## Files
- `rtl/`, `examples/` (adds prefetch tests), `host/`, `baseline-host/` (v6 baseline client used for the A/B runs), `tests/`, `tools/`.
- `DESIGN.md`, `PROTOCOL.md`, `RESULTS.md`, `artifacts/` (`memory-speedup.svg/png`, `comparisons.csv`, `results.json`), `logs/`.
- `NOTES.md`, `WORKING.md` - original lab notes.

Uses `../shared/`.
