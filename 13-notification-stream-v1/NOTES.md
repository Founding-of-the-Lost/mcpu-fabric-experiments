# Compact attention transport experiment

Separate from the frozen v8 core; no FPGA programming or main-protocol change.

Proposed32-bit word: bit31 valid, bits30:24 application flags, bits23:16 event kind, bits15:0 producer-defined ID. Empty reads return0; a valid zero-payload event is0x80000000. Reserving a valid bit lets a future32-bit read communicate empty/data without an extra status read. Kinds and IDs are data; applications explicitly choose their meanings.

The same-clock16-entry FIFO bypasses storage when empty and ready, adding no register stage on that path. Buffered operation preserves order, supports one accepted/delivered event per clock, and permits simultaneous pop/push when full. The producer must hold valid/data until ready. Reset intentionally discards queued data and requires a coordinated reset protocol.

A word can refer to separately stored details. Producers must preserve referenced details until acknowledgment, or specify versioned/latest-state semantics. This module does not implement detail ownership, event coalescing, interrupts, DMA, PCIe, or clock-domain crossing. An asynchronous bridge and host synchronization are required for different clocks. One word does not imply delivery in one CPU cycle.

Python abstract deque vectors exercise bypass, full replacement, pointer wrap, sustained backpressure, reset and randomized traffic. Rust no_std codec tests cover format boundaries and malformed words. Results remain simulations until integrated and physically tested. Distribution licensing remains undecided; all module/code in this experiment is newly written.

## Additional notification validation — 2026-10-28
Independent deque parameter sweep passed18 cases: depths2/4/8/16/32/64, seeds1/1296257109/3735928559,361625 simulated cycles. Each case checks ready/valid/data/occupancy per cycle, retained output stability, full simultaneous replacement, source holds under stalls, repeated resets and final drain. Accepted events equal delivered events plus explicitly reset-discarded events. Smallest/largest depths also passed XSim with seed3735928559. Existing102081-cycle dual-simulator run remains separate; counts are not physical transactions. Source hashes and per-case counts/vector hashes are in notification-stream-v1/artifacts/PARAMETER-SWEEP.json and XSIM-BOUNDARY.json. Reproducible generation/runner scripts and logs saved. No MCPU RTL, frozen candidate5 input, pin constraints or loaded image changed by this work.