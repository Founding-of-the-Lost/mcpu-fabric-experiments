# Programmable MCPU node fabric: physical results

The first complete implementation of the declared v5 core contract is programmed and tested on the Kintex-7. Runtime CPU configuration selects node operations, connections, masks, constants, memory windows and publication behavior without rebuilding the FPGA image. This is a bounded framework implementation, not completion of every proposed peripheral, memory hierarchy or distributed-mesh integration.

## Implemented capability

Sixteen parallel 32-bit retained-state nodes select from 32 memory banks,16 previous-tick node outputs,a constant,or the logical epoch. The32 banks retain128 KiB. Fifteen operations cover comparisons, Boolean filters, arithmetic, conditional selection, accumulation and logical-tick counters. Relevance masks suppress unnecessary candidate captures. Atomic shadow commits activate a new network generation. A16-frame FIFO returns tagged prepared values and stops safely before overflow; the CLI and reusable Rust client drain/resume using the exact source cursor.

Every node edge delays one logical tick. COMMIT is a new activation that invalidates all relevance caches; trigger-sensitive accumulators can fire once after commit even when their numerical input is unchanged. This is explicit activation behavior, not an idempotent configuration edit. Logical timers advance only while ticks execute. Runs are finite, up to 65,535 ticks, rather than an indefinite background peripheral scheduler.

## Physical evidence

6,301 complete request/reply records cover the primary campaign, six example configurations and final cleanup. Every reply matched the independent Rust raw-memory reference, including CRC, state, output values and counters. A separate reusable-client application delivered100 frames and checked every value against direct mathematical expectations, without running the oracle in its execution path. Across those campaigns and the client application,140,153 logical ticks completed. No physical mismatch was observed; this finite evidence is not an exhaustive proof.

The primary campaign has1,598 commands,87valid/partial tick commands,8,719completed ticks and all 15 operations exercised. Twelve rejected commands preserved exposed state. Deliberate full-queue stops are tested separately from rejected metadata; partial runs commit completed ticks and report their remaining work/cursor.

All six configurations below used the same physical image:

| Configuration | Recorded commands | Completed ticks | What it demonstrates |
| --- | --- | --- | --- |
| Sensor filter | 22 | 12 | Masked changes, thresholds, delayed Boolean composition, accumulation |
| Feedback / timer | 22 | 12 | Retained feedback, logical timing, pulse detection and conditional output |
| Memory preparation | 36 | 8 | Parallel sums, differences, minima, masks and gated prepared values |
| Maximum runs | 263 | 131,070 | Two65,535-tick runs: all 16 counters and all 32 memory sources, with row wrap |
| Routing sweep | 4042 | 132 | All 50 sources into both ports of all 16destinations:1,600selectable connections |
| Lossless resume | 316 | 100 | 100 ticks and 100 frames, six full-queue stops, exact continuing source rows |

The sensor example loads the raw value1, then257. Its configured low-byte mask treats both as1, so ticks5–8 produce no new output. A threshold change later causes publications at epochs9,10and11as the change propagates through the configured threshold, Boolean and accumulator nodes. The actual output log contains only four prepared frames, at epochs1,9,10and11. This demonstrates relevance handling and linked state, not a sensor-to-CPU system benchmark.

The reusable-client test independently checks100 ordered source/counter frames through six full-queue stops, ending at source offset1700, queue occupancy0,600execution clocks and 100completed ticks. It uses the public Client.transact/execute_lossless and Reply.entries APIs. Old queued frames carry their original configuration generation after commits. The final cleanup reset leaves zero counters, empty queue and no enabled memory banks; flash was never written.

## Matched relevance controls

Three same-image pairs use identical networks, inputs and final prepared results. Diagnostic full evaluation schedules otherwise redundant candidate captures. Accumulators preserve their semantic trigger behavior in this diagnostic mode.

| Input | Ticks | Filtered candidate captures | Full candidate captures | Capture-count ratio | Execution clocks, both modes |
| --- | --- | --- | --- | --- | --- |
| Unchanged retained memory | 4096 | 16 | 65,536 | 4096.000x | 24,576 |
| All-source generated changes every4 ticks | 64 | 272 | 1,024 | 3.765x | 384 |
| One-source-at-a-time generated changes | 64 | 47 | 1,024 | 21.787x | 384 |

These are scheduled capture counts, **not speedups or energy ratios**. All nodes still visit the relevance logic on each tick, and each tick still takes six clocks in both modes. The global clock and input scan remain active. In the 4,096-tick unchanged case,16 candidate captures replace65,536, but both executions take24,576clocks and publish one logical frame. This directly distinguishes suppressed downstream work from unchanged total scheduling latency.

![Capture suppression and unchanged scheduling](artifacts/capture-controls.svg)

## Validation and implementation cost

- Both Icarus and XSim passed 1,598 fixtures/1,596 engine commands, with 91 independent elapsed-clock assertions per simulator. Bad-CRC/version packets are transport-owned and do not reach the engine. Both simulators also passed the 263-command maximum-length suite.
- UART simulation passed 33 transactions, including CRC/version rejection, partial-packet timeout and parser recovery. Standalone memory testing read all 65,536 locations after clear and passed 131,072 patterned writes and 131,072 patterned reads.
- Additional RTL suites passed 4,042routing-sweep commands and 316lossless-resume commands. Three syntactically valid injected defects—wrong arithmetic, missing configuration invalidation and corrupted output masks—were all detected.
- Ten Rust unit tests passed, including all 1,280 single-bit reply corruptions, CRC-valid illegal metadata, delayed feedback, accumulator side effects and cursor-preserving recovery. Formatting and strict Clippy passed. Host runtime validation is Windows only; Linux/macOS host runtime was not established.
- Final routed estimate50.75 MHz satisfies the 50 MHz constraint, using the conservative-1database for the vendor-listed-2device. Source/netlist/FASM/bitstream bindings, bitstream structural readback and volatile JTAG startup HIGH passed. No force/timing-fail/constant-holdout overrides were used. Final routing has zero warnings; all registers/memories use the single reviewed clock domain and only clock/UART board ports are exposed.

Mapped resources: **9,051 registers, 34,008 LUT primitives,32 RAMB36,99 RAM32M distributed-memory primitives,0 DSP and 1 BUFG**. All 32BRAM read-enable ports and all 16 candidate-register capture enables were audited as dynamic controls. LUT primitive totals exclude the separate RAM32M count and are not routed slice occupancy or power measurements.

## Failed hypotheses and corrections

The34.62 MHz candidate was not assembled/programmed. Its measured critical path ran from command arguments through validation into global register enables. Registering validation improved the next routed result to 48.52 MHz, which was also rejected. That candidate's critical path ran from routing descriptors through the computed active-bank mask into retained source enables. A balanced bank-usage mask cached atomically at COMMIT produced the final50.75 MHz result. The clock requirement was not relaxed. Both failed candidates are archived with sources and diagnostics.

The initial fixture reader used the wrong byte order and skipped engine transactions. This false pass was caught and excluded; byte order was corrected and an exact engine-transaction-count assertion added. A test log named routing.log later collided with an intermediate router log; that partial evidence was preserved as such, and the final build uses distinct pnr.log and test-routing.log files. The final timing/warning evidence is clean. Cursor review also identified that partial runs needed their exact next row offset; explicit initial/returned cursors and automatic client resumption were implemented and tested.

All 90files from the previous v4 project remain hash-identical to the verified backup. Existing papers and earlier experiments are preserved.

## Limits

The tests use internally generated stress data or host-provided synthetic examples. They are not a SLAM application, physical sensor/robotics integration, model-training benchmark or real storage workload. The CPU loads this board's source memory through UART between runs; there is no concurrent live-data ingress during a run. A direct memory/peripheral adapter is needed to assess the original near-input/near-memory whole-system benefit without CPU transfer overhead.

External DDR, PCIe/DMA, USB-host drivers, GPIO reactions, wall-clock timers and multi-FPGA meshes are not implemented. Bank windows have independent starting rows but a shared run step, rather than independent asynchronous request queues. Operations and capacity are bounded by the published v5 contract. COMMIT activation semantics and one-tick edges must be respected by programs.

The fixed160-byte inspection reply still takes about 13.9ms to serialize at 115200baud, before request/handshake overhead. Publication masks identify prepared values, but wire frames are not variable-length compressed packets. Initialization, configuration, memory loading, verification and communication must be included for system latency. Nominal schedule-derived rates are not measured external bandwidth.

No FPGA watts/joules or new CPU-versus-FPGA speed comparison were measured for this architecture. Prior v4 CPU results concern a different fixed workload and cannot establish v5 superiority. More programmable routing has real area/timing costs; there is no evidence that GPIO count is the only practical scaling limit. The earlier vectorless power estimate remains rejected. No general acceleration, energy efficiency or novelty claim follows.

## Reproduction and artifacts

See README.md, ARCHITECTURE.md and PROTOCOL.md for programming and contracts. Sources, six .mcpu examples, dependency-free Rust client/CLI, standalone lossless application, packet logs, CSV/JSON audits, mapped netlist and both failed candidates are included. tools/verify_build.py binds preprogram evidence; tools/summarize_results.py independently decodes recorded results. All sources are original project code; distribution licensing remains undecided.

Final bitstream SHA256: `b80e6de8dc25536535a039ba725c634b5a29a99bede0b9c2b88c076556bc6975`. Build uses pinned Yosys 0.63+173/rev66306a8ca, nextpnr/openXC7rev0eae9fb and prjxray databasea8fd3f462b6af16775babe5f938d257fc7e2a097; Vivado 2025.2provides XSim/JTAG. Open-tool timing and finite hardware tests are not full vendor signoff or formal equivalence proof. Exact bindings and complete inventory are in artifacts/BUILD-SHA256SUMS, PREPROGRAM-VERIFIED.json and FILE-SHA256SUMS.txt.
