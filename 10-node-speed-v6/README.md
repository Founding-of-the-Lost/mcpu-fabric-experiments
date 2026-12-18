# 10 - Node speed (v6)

Same fabric as v5, made faster: source reuse, registered no-work completion and guarded quiet batching. A RUN flag keeps the old schedule for A/B tests on one image.

**Result (on hardware):** counter/feedback networks 1.5x faster than v5; 2,048-row sparse memory 1.198x faster. Lossless feedback test: 16 identical frames in 64 clocks instead of 96. Routed at 53.61 MHz.

**Caveat:** the best optimized CPU version was still faster in all 19 benchmark cases. No power or end-to-end measurement.

## Files
- `rtl/`, `examples/`, `host/` (adds `bench.rs`), `tests/`, `tools/` (incl. `verify_build.py`, `write_report.py`).
- `PROTOCOL.md`, `RESULTS.md`, `artifacts/` (`comparisons.csv`, `results.json`), `logs/` (large raw logs cut to excerpts).
- `NOTES.md`, `WORKING.md` - original lab notes.

Uses `../shared/`.
