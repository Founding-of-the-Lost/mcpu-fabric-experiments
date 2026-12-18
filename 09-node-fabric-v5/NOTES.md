# Programmable MCPU node fabric v5

**Completed, programmed and physically tested.** See [results](RESULTS.md), [architecture](ARCHITECTURE.md) and [protocol](PROTOCOL.md). All six example configurations ran on the same bitstream. The recorded campaign contains6,301complete request/reply packets, plus100independently checked frames from the reusable client application. Final routed estimate50.75MHz passes50MHz; all normal physical results matched their references. This is a complete implementation of the declared bounded core, not every future physical adapter or mesh.

This revision implements a reusable synchronous data-flow framework, rather than another fixed bank-statistics controller. The same bitstream accepts CPU-configured node operations, connections, relevance masks, constants, memory windows and publication policies. Sixteen 32-bit nodes execute in parallel over 32 retained-memory banks (2048 x 16 bits per bank, 128 KiB total). Every node-to-node edge delays one logical tick, so feedback is defined and combinational cycles cannot occur.

These are bounded implementation choices, not claims that the user's full architecture is limited to this size. The goal is a complete, usable implementation of this declared contract. External DDR/storage/USB-host/GPIO adapters, wall-clock timers, model training, arbitrary zero-delay graph scheduling and multi-FPGA meshes are not implemented.

## Programming model

A configuration has 16 descriptors and 32 memory read windows. Write shadow descriptors/windows, then COMMIT atomically activates the entire configuration, increments its generation and invalidates all relevance caches. Retained memory, node outputs and queued events survive COMMIT. COMMIT is a new network activation, not an idempotent edit: every enabled node is semantically triggered on the next tick. An accumulator can therefore add once after a commit even if its numerical input is unchanged; use memory writes for ordinary input updates without recommitting. Frames carry the generation that produced them, so queued old-network output remains identifiable. RESET clears memory, both configurations, outputs, queue and counters.

Each enabled node selects two sources: 0..31 are zero-extended 16-bit memory-bank values, 32..47 are the 16 previous-tick node outputs, 48 is that descriptor's immediate constant, and 49 is the upcoming logical epoch (wrapping u32). Both operands are masked before relevance comparison and computation. Operations with one input ignore the second input for relevance. Changes to configuration force a fresh evaluation even if the previous operands were identical. Always-evaluate flags and epoch inputs represent temporal dependencies explicitly.

| Opcode | Operation |
| --- | --- |
| 1 | Copy A |
| 2 / 3 / 4 | Bitwise AND / OR / XOR |
| 5 / 6 | Wrapping u32 add / subtract |
| 7 | Unsigned absolute difference |
| 8 / 9 | A == B / A > B, yielding 0 or 1 |
| 10 | A != 0 ? B : immediate |
| 11 | A AND immediate |
| 12 | Accumulate A into retained output when semantically triggered |
| 13 / 14 | Unsigned minimum / maximum |
| 15 | Modulo counter: prior >= immediate ? 0 : prior + 1; requires always flag |

Descriptor flags: bit0 enable, bit1 publish changed result, bit2 always evaluate, bit3 publish whenever semantically triggered (even if output did not change). Mask and immediate are u32. Disabled nodes retain their last output. Accumulation with always clear fires once per relevant input change; always set accumulates every tick. Diagnostic full-recompute mode must not introduce extra accumulator side effects.

A tick reads all active banks at (configured window + run offset) modulo 2048, latches sources, selects/masks operands, decides relevance, evaluates operations, and commits all node results together. It takes six clocks. The offset starts at the command-selected offset (zero by default) each RUN and advances by the configured step each tick. Memory writes happen between commands; this board transport does not ingest live data concurrently during a RUN. This is not an asynchronous peripheral interface. Logical timers advance only when ticks execute, not by wall time.

## Prepared outputs and overload

A 16-frame FIFO stores changed/triggered node IDs with the tick, configuration generation and resulting values. Host Reply.entries() returns only values whose publication bits are set. Multiple node publications in one tick share one frame. Node arithmetic keeps its retained values even when publication is disabled.

A full FIFO blocks the next tick. A multi-tick command stops at a completed tick boundary with status5 and a remaining-tick count; no frame is overwritten. Pop queued frames before resuming with the returned source-row cursor. The CLI and Client.execute_lossless handle this automatically, preserving the exact stepping stream. Conservatively, even a tick that might publish nothing is blocked while full. Empty pop returns status6. These are normal flow-control statuses, not rejected commands. Old popped-frame data remain visible until another successful pop.

Diagnostic sink mode counts publications but intentionally does not enqueue them. It is only for autonomous stress tests; it is not lossless output delivery. Full recompute is a same-semantics diagnostic control that executes otherwise skippable pure operations. It does not make unchanged accumulators add again.

## Host use

Dependency-free Rust library and CLI in host/. Windows serial adapter uses COM5 at115200/8N1. Client.transact sends one command and validates the complete CRC reply. The independent Model supplies the test oracle; the hardware graph does not depend on executing that model in normal client use. Scripts are parsed as integers and explicit commands; imported expressions are never executed.

Examples require the final v5 image. Run `mcpu-node-fabric.exe --run examples/sensor-filter.mcpu COM5 logs/sensor-raw.jsonl`. The host resets first, loads the network/data, commits it, executes ticks and prints prepared frames. Tick commands automatically drain/resume a full queue without replaying source rows. Other examples are feedback-timer.mcpu and memory-preparation.mcpu. No FPGA rebuild is required between them. `--script-fixtures SCRIPT FILE` runs an offline reference; `--fixtures FILE` emits the full test campaign; `--hardware COM5 RAW_JSONL` executes it against the device. The raw reply is flushed to disk before any assertion.

The library exposes Client, Reply, Node, packet encoding and the oracle. Status and remaining ticks must be handled by callers; the client never silently discards queued output. All physical input in these examples arrives through real UART memory-write commands, but measured autonomous stress sources are explicitly synthetic. UART overhead remains substantial and does not demonstrate external memory bandwidth or faster whole-system execution.

Original Rust/Verilog; distribution license remains undecided. Build uses the same pinned external toolchain as v4. No upstream implementation code imported. Temporary stage C:/Users/user/AppData/Local/Temp/mcpu-node-v5, final Linux build /opt/mcpu-node-v5-final. Program only the reviewed volatile JTAG target after simulation, timing, artifact and source gates. No flash writes.

## Ready-to-run files

The FPGA is currently loaded with v5 in volatile configuration. Power cycling does not preserve this image in flash. The verified bitstream is artifacts/mcpu_banked.bit; program_nodes.tcl restores it through the known JTAG target after tools/verify_build.py passes. Existing v4 files and the90-file verified backup are unchanged. No flash programming is part of this project.

Prebuilt Windows binaries: artifacts/mcpu-node-fabric.exe (CLI), artifacts/lossless.exe (standalone client example). Run a configuration with `artifacts/mcpu-node-fabric.exe --run examples/sensor-filter.mcpu COM5 sensor-raw.jsonl`. Other files demonstrate feedback, memory preparation, all routing choices, maximum-length runs and automatic lossless resume. The program resets state before each file. For persistent CPU-controlled sessions use the dependency-free Rust Client API; host/examples/lossless.rs shows a real100-frame lossless session without the oracle in its execution path.

The standalone application runs as `artifacts/lossless.exe COM5 client-frames.jsonl`. It expects100ordered frames, six full-queue stops and final source cursor1700. It leaves its result state intact; the CLI resets before the next example. The final verified campaign left the board clean via logs/cleanup-raw.jsonl.
