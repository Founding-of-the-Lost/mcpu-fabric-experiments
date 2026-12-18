# 13 - Notification stream (v1)

A side experiment: a compact 32-bit "attention" word (valid bit, flags, event kind, 16-bit ID) and a 16-entry same-clock FIFO to carry events to a host later.

**Result (simulation only):** passed a 102,081-cycle dual-simulator queue test, an 18-case parameter sweep (depths 2 to 64, 361,625 cycles), and 6 deliberate mutations were caught.

**Caveat:** synthesized only. Never integrated or run on hardware.

## Files
- `rtl/attention_fifo32.v`, `tests/tb_notification.sv`.
- `tools/` - parameter sweep, mutation tests, synthesis script. The 3.4 MB vector file for the main 102,081-cycle test is left out (its generator was not kept with the folder). `tools/parameter_sweep.py` makes fresh vectors for the sweep cases.
- `host/` - small Rust decoder library.
- `artifacts/` - sweep, validation and mutation results.
- `NOTES.md` - original lab notes.
