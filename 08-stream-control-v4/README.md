# 08 - Stream control (v4)

Pipelines v3. Memory reads, old-value capture and write-back now overlap, so one 32-value row finishes every clock instead of every three. The full-memory checker is pipelined too.

**Result (on hardware):** 802 commands, 148 runs, 1,114 frames, 44.6 million values; all normal runs matched the Rust oracle byte for byte. Compute up to 2.98x faster than v3 for the same inputs and outputs.

**Caveat:** against an optimized single-thread CPU, the FPGA was faster in **0 of 24** cases (best ratio 0.94x). See `CPU-COMPARISON.md`.

## Files
- `rtl/bank_engine.v`, `rtl/bank_top.v`; `tests/` (fixtures left out); `host/`; `tools/`.
- `build.sh`, `program_stream.tcl`.
- `RESULTS.md`, `CPU-COMPARISON.md`, `artifacts/` (CSV, JSON, SVG plots), `logs/` (raw logs cut to excerpts where large).
- `NOTES.md`, `WORKING.md` - original lab notes.

Uses `../shared/`.
