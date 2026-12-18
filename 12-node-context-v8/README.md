# 12 - Node context (v8)

Adds four independent contexts that share the same 16 nodes and 32 banks. Each context has its own outputs, dependency history and epochs, so independent work can hide feedback latency. This took eleven design candidates: some failed timing, one (candidate 9) passed simulation but failed on hardware (a counter came out 1972 instead of 1984) and was rejected. Candidate 11 is the one kept here.

**Result (candidate 11, on hardware, 2026-10-29):** routed at 50.65 MHz (seed 5). 30,311 full request/reply records plus 237 reply-only frames passed independent audits. Matched on-chip kernels ran 3.25x to 4.0x fewer cycles than a four-clocks-per-row control mode on the same image (48 pairs); dense 64-row sink went from 258 cycles (v7) to 68, with identical output frames. RAM self-test caught and recovered all 64 injected faults over 262,144 word checks.

**Caveat:** component-kernel cycles with setup and UART excluded. Not a whole-PC speedup or energy result. 128 KiB on-chip data only; no live input during a run.

## Files
- `rtl/fabric_engine.v`, `rtl/bank_top.v` - candidate 11 source.
- `examples/*.mcpu` - context, routing, safety and benchmark programs.
- `host/` - Rust host (`contexts.rs` adds context support; examples incl. `memory_self_test`).
- `tests/` - 23 testbenches; fixtures over 500 KB are left out (regenerate with the host).
- `tools/` - build, route (`fresh-route.py`), audits, mutation tests, deploy script.
- `PROTOCOL.md`, `artifacts/` (`context-results.json`, `context-measurements.csv`, audits), `logs/`.
- `history/` - progress notes from candidates 1 to 11. They are older than the final result and say "no hardware result yet"; read `history/candidate9-11-results.md` for the end of the story.

Uses `../shared/`.
