# V7: overlapping memory reads with programmable processing

V7 is programmed and physically tested on the Kintex-7 at nominal 50 MHz. It improves the throughput of the existing retained-memory preparation framework without reducing its 16-node or 32-bank/128-KiB capacity. PCIe was not required. Flash was not written.

## Measured improvements

| Actual board workload | V6 kernel clocks | V7 kernel clocks | Improvement |
| --- | ---: | ---: | ---: |
| 64 changing rows across all 32 memory banks | 384 | 258 | 1.488x |
| Existing 2,048-row sparse-memory benchmark | 10253 | 6159 | 1.665x |
| RAM-free counter and feedback benchmarks | unchanged | unchanged | 1.000x |

The dense case processes 64 rows of 32 16-bit inputs, preparing sixteen 32-bit sums per logical tick. Those inputs change on every row. The first row still requires load/capture; subsequent row reads overlap the current tick. Its kernel changes from 7.68 us to 5.16 us. This is a genuine elapsed-clock reduction, not a count of suppressed work. The lossless version is also tested, preserving every queued output while stopping and resuming at queue boundaries.

For the existing memory benchmark, execution changes from 205.06 us to 123.18 us. These conversions use nominal, uncalibrated 50 MHz. Each of the 19 existing matched cases has two warm jobs and three measured repeats per mode. All 19 are unchanged or faster; there is no averaged speedup hiding regressions. The per-case table below includes unchanged cases.

![Measured memory kernel times](artifacts/memory-speedup.svg)

## What the pipeline does

V6 waits until current processing finishes before issuing a new-row memory read. V7 issues that read during current-row operand evaluation and retains the returned row in the BRAM output registers. The next tick consumes that prefetched row, while the held registers retain the committed logical row. This separation preserves source-mode transitions and allows prepared rows to survive queue stops. Feedback edges still delay one logical tick. Source selection, operations, masks, atomic configuration, generation tags and FIFO semantics are preserved.

The pipeline requires retained-memory fast mode, a nonzero step, an active bank and another tick remaining. Legacy RUN bit4 retains the original six-clock schedule. Synthetic sources are unchanged. Writes and configuration commits invalidate memory caches. A prefetched row can survive a full-queue stop without advancing logical state. A direct memory-read command invalidates that cache because it overwrites a BRAM output; writes, configuration and reset also invalidate it. No concurrent external writer is supported.

This is a partial pipeline: it hides the two source-load/capture phases behind processing. A changing graph still takes four kernel clocks per subsequent tick, or 80 ns nominally. The first cold memory tick takes six clocks, or 120 ns. It is not a one-batch-per-clock architecture. RAM-free feedback is unchanged because the node dependency/ALU/commit sequence was deliberately preserved. The three dispatch clocks and UART are additional latency outside the kernel counter.

## Hardware cost and timing

Final routing meets50 MHz: estimated 58.24 MHz. The board still runs at50 MHz. Tool timing estimates are not measured oscillator frequency or analog margin characterization.

Mapped design: 9,206 registers, 36,316 LUT primitives, 1,227 CARRY4, 1 DSP,32 RAMB36 and99 RAM32M. V6 used9178registers and35543LUT primitives: this revision adds 28 registers and 773 LUT primitives. Node count and retained-memory capacity are unchanged. These are mapped primitive counts, not routed slice occupancy or watts.

The audit checks one clock domain, the same three external pins (G22 clock,B20 RX,C22 TX), dynamic enables on all 32BRAM read ports and all 16candidate register groups, and no inferred latches. Synthesis warnings about replacing small state arrays with registers are expected; routing warnings are classified in the saved audit.

## Verification and evidence

- Full v6 backup verified byte-for-byte: 225 files at `\\<NAS>\share\FPGA\backups\before-prefetch-v7-20261027-192217\node-speed-v6`. The original project is retained in place.
- Rust 14unit tests, formatting and strict all-target Clippy pass.
- Icarus and XSim check the main1599-command campaign, legacy1599 and safety113. XSim runs the full6028-command benchmark; Icarus runs a6028-command counterpart with long jobs capped at2048ticks. Every accepted RUN in these fixtures has an independent elapsed-clock assertion in addition to the reply/cycle oracle.
- Both simulators run a direct prefetch-on/prefetch-off differential test:4312commands,18RUNs,569prefetch issues,2346vs3484kernel clocks. All functional snapshot fields match; only execution clocks and eliminated-source-phase diagnostics differ.
- The maximum-length differential suite has268commands and327740logical ticks, including65535-tick jobs across all 32banks, forward/reverse/wrapping steps, full evaluation, fixed-row reuse, writes, configuration invalidation and the literal legacy schedule.
- Six earlier unsafe scheduler mutations and six new broken-prefetch variants are detected. These are bounded tests, not a universal proof of all possible graphs.
- UART framing/timeout recovery33transactions, complete RAM initialization/pattern test, maximum-count stress263, routing4042 and queue-resume316 pass.
- Physical board logs contain 18,953 v7 request/reply pairs. The new dense-memory baseline4312commands and long-memory baseline268commands and queue-stop/source-mode baseline259commands were recorded on actual v6 hardware before reprogramming.
- The queue-stop/source-mode baseline uses the original v6 Model and a baseline worker with only numeric readmemory/runpart script dispatch added; baseline-host preserves that source. The full primary, benchmark and matching application streams are compared against saved physical v6 results. Requests and functional reply bodies match. The legacy primary stream matches byte-for-byte, including clocks. All physical replies are CRC checked.
- The standalone lossless Client path checks100frames using independent arithmetic expectations instead of executing the software Model. All100values,epochs,masks and generations match; kernel clocks reduce600 to 402, with the same six queue stops and cursor 1700.
- Final reset/query leaves clear state and an empty queue. Only the verified final image was loaded using volatile JTAG.

Bitstream SHA256: `b7e3d9e2985d2c87d5bcf908ba3d1c621f8fa6373b73fd16131a4e308e7cd57e`. Source hashes, host/fixture bindings and timing gates are in [PREPROGRAM-VERIFIED.json](artifacts/PREPROGRAM-VERIFIED.json). Physical summaries are in [results.json](artifacts/results.json) and [comparisons.csv](artifacts/comparisons.csv). Raw packets, simulator logs, resource audits and deliberate-failure logs remain in this project. Final inventory and verification are recorded separately.

## Meaning for the CPU-enhancement objective

This improves how quickly the MCPU can inspect retained data and prepare results. It does not yet measure how much CPU time a real combined application saves. No new CPU comparison or power measurement was performed for this revision. The earlier optimized-CPU results remain historical evidence, not an explanation of whether a CPU-plus-MCPU application benefits.

UART remains a slow control/report link. Kernel timing excludes data loading, configuration, host waiting and result transport. All32banks here are on-chip BRAM, not external SRAM, DDR or storage. A continuous four-clock batch schedule corresponds to800MB/s of internal32x16-bit row inspection at50 MHz; this is not measured external ingress or host-delivered throughput. Lossless output currently requires draining a16-frame FIFO over UART, so the end-to-end application rate can be far lower. Larger queues cannot fix a permanently slower consumer.

Parallelism still depends on independent banks, sufficient ingress/output bandwidth and correct dependencies. Concurrent writers or wall-clock control require explicit invalidation/scheduling adapters. Pipelining can increase activity per second; no energy reduction is inferred. Further throughput would require changes such as overlapping independent contexts, deeper data paths or a faster interface, with their own tests.

## Development corrections and limitations

Candidate1 placement40.31MHz and candidate2 placement42.23MHz missed50 MHz. Both were stopped before final routed timing and never programmed; interrupted Icarus jobs are inconclusive, not passes. Sources/netlists/logs are archived. Registering the next offset improved the address path but did not solve timing. Structural analysis then found a17LUT-level held-register enable path through publication/queue decisions (versus7levels in v6). Separating prefetched BRAM outputs from committed held values removed that coupling; final source was reverified. The stale-held mutation escaped the initial dense test but was detected by the targeted queue-stop/source-switch test. Icarus initially rejected forward declarations of the new control wires; declaration order was corrected before synthesis. XSim needed an explicit default timescale. A proposed mutation that changed only the PREFETCH default did not affect the explicitly parameterized test instance; the issue signal was then disabled instead and the test detected it. No failed variant was programmed. Unexecuted v6-only helper copies were removed from the new project; the original and backup remain intact. All conclusions are scoped to the saved digital and physical test campaigns.

## Existing benchmark grid

| Workload | Ticks | V6 clocks | V7 clocks | Speedup |
| --- | ---: | ---: | ---: | ---: |
| static_zero | 1 | 1 | 1 | 1.000x |
| static_zero | 16 | 1 | 1 | 1.000x |
| static_zero | 2048 | 1 | 1 | 1.000x |
| static_zero | 65535 | 1 | 1 | 1.000x |
| static_nonzero | 1 | 1 | 1 | 1.000x |
| static_nonzero | 16 | 1 | 1 | 1.000x |
| static_nonzero | 2048 | 1 | 1 | 1.000x |
| static_nonzero | 65535 | 1 | 1 | 1.000x |
| independent_counters | 1 | 4 | 4 | 1.000x |
| independent_counters | 16 | 64 | 64 | 1.000x |
| independent_counters | 2048 | 8192 | 8192 | 1.000x |
| independent_counters | 65535 | 262140 | 262140 | 1.000x |
| epoch_feedback | 1 | 4 | 4 | 1.000x |
| epoch_feedback | 16 | 64 | 64 | 1.000x |
| epoch_feedback | 2048 | 8192 | 8192 | 1.000x |
| epoch_feedback | 65535 | 262140 | 262140 | 1.000x |
| sparse_memory | 1 | 3 | 3 | 1.000x |
| sparse_memory | 16 | 83 | 53 | 1.566x |
| sparse_memory | 2048 | 10253 | 6159 | 1.665x |
