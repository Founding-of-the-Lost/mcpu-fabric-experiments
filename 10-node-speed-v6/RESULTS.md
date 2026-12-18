# Node-speed v6: measured FPGA speed improvements

V6 is programmed and physically tested on the Kintex-7. It reduces elapsed FPGA clocks while preserving the programmable v5 node semantics. No PCIe connection was used or required for these tests.

The main changing-state result is **1.5x faster FPGA execution** for counter and coupled-feedback networks. The 2,048-row sparse-memory case improves **1.198x**. A lossless feedback program produces every prepared frame in **64 clocks instead of 96**, with all 16 frames exactly matching the original v5 hardware. These are improvements over our own FPGA design, not claims of desktop CPU superiority.

## What changed

1. A valid retained source row can bypass the two memory-load/capture phases. Memory writes, configuration commits and resets invalidate this cache. Synthetic sources retain their required updates.
2. When registered execution flags show no work, the ALU stage performs the tick's commit bookkeeping directly. This removes a clock without putting the wide operand comparisons on the state-control path.
3. A settled, immutable network can batch quiet logical ticks. Eligibility requires fixed source offset, no used epoch or always-triggered dependencies, no changing node output, valid source state, and compatible output capacity. All node outputs, logical epochs, publication behavior and required counter updates are preserved.

RUN bit 4 retains the original six-clock schedule on the same v6 image. The physical v5 baseline was also recorded independently before reprogramming, so the legacy comparison is not merely an assumed model. The active optimization changes control flow and real elapsed clocks; it is not a relabeling of candidate-capture counts.

## Physical measurements

| Workload | Logical ticks per job | V5 / legacy clocks | V6 clocks | Kernel speedup |
| --- | --- | --- | --- | --- |
| Coupled epoch-driven feedback | 65,535 | 393,210 | 262,140 | 1.500x |
| Independent counters | 65,535 | 393,210 | 262,140 | 1.500x |
| Sparse memory scan, unique rows | 2,048 | 12,288 | 10,253 | 1.198x |
| Sparse memory scan, short job | 16 | 96 | 83 | 1.157x |
| Lossless feedback, all frames retained | 16 | 96 | 64 | 1.500x |

At nominal 50 MHz, the long feedback kernel changes from **7.8642 ms to 5.2428 ms**. The memory scan changes from **245.76 us to 205.06 us**. Clock ratios are exact for these recorded schedules; conversions to time assume the uncalibrated nominal board oscillator. The routed estimate of 53.61 MHz is timing margin, not the running frequency.

Each measured benchmark has two warm-up jobs and three recorded repeats per mode. The 19 matched cases yield 57 measured fast/legacy pairs. The FPGA retains state across jobs. The CPU measurements use the same warm-state condition. Initialization, RAM loading, network configuration, UART and result inspection are outside kernel timing. Adding the three request/validation/dispatch clocks gives the engine-only latency shown in the detailed table below; this still excludes communication and setup.

## Quiet batches are a separate result

Once a static network has settled, a warm job containing 65,535 quiet logical ticks can advance in one kernel clock instead of 393,210 literal legacy clocks. Including dispatch, that is four versus 393,213 engine clocks. This is **known-unnecessary-work elimination**, not execution of 65,535 changing-data computations in one clock. The CPU also uses fixed-point and analytical shortcuts and remains faster on these cases.

The optimization is valid only under the published serialized, immutable-input contract. It cannot advance past unknown future peripheral events. Any future concurrent memory/DMA writer must participate in cache invalidation and event scheduling. Logical ticks are not wall-clock deadlines. Used epoch inputs and always-triggered nodes prevent this batching, including unchanged values that must still emit an event every tick. A full queue preserves the conservative v5 stop behavior.

## Optimized CPU comparison

The measured CPU was an **Intel Core i7-14700**, using one thread. GNU Rust 1.78 release code targets the native CPU. Frequency and affinity were not locked. Each candidate has eight trials of at least 50 ms; short jobs are timed in batches to amortize clock-reading overhead. Minima, medians, maxima, batch sizes and repetition counts are saved.

There are 41 measured candidate records across 19 cases. Candidates include a cached interpreter with fixed-point skipping, specialized feedback and packed-input kernels, analytical independent counters, and memoization of repeated pure-memory jobs. The last shortcut is valid here because the input and program do not change and the sink-mode contract needs final values, logical epoch and publication count—not every intermediate frame. Cache construction happens during the two warm-up jobs, as does FPGA warm-up. This is not a fresh-input streaming benchmark.

The fastest measured CPU candidate won **all 19 component cases**. For the changing 65,535-tick feedback job, its median was **838.099 us**, versus the FPGA's **5242.800 us**: the optimized CPU was about **6.26x faster**. For the memory job, the nonmemoized packed kernel took **3.630 us**, while the repeated-job memoized candidate took **3.070 ns**. Both beat the FPGA's 205.06 us. These comparisons explicitly allow software to eliminate work too.

Selecting the fastest candidate per case is an optimistic CPU envelope, not a measured adaptive dispatch system. Specialized candidates are handwritten for these workloads, not a general graph compiler. Input preparation and CPU row-layout conversion, allocation, resets, configuration and correctness checks are excluded. Both paths use warm in-memory state. These are component comparisons, not a complete application, external-memory or transfer benchmark.

| Workload | Ticks | V6 clocks | Legacy / V6 | Best CPU ns | CPU / FPGA kernel time | CPU method |
| --- | --- | --- | --- | --- | --- | --- |
| static_zero | 1 | 1 | 6.000x | 3.697 | 0.184850x | cached_interpreter_with_fixedpoint |
| static_zero | 16 | 1 | 96.000x | 3.820 | 0.191000x | cached_interpreter_with_fixedpoint |
| static_zero | 2,048 | 1 | 12288.000x | 3.723 | 0.186150x | cached_interpreter_with_fixedpoint |
| static_zero | 65,535 | 1 | 393210.000x | 3.784 | 0.189200x | cached_interpreter_with_fixedpoint |
| static_nonzero | 1 | 1 | 6.000x | 3.788 | 0.189400x | cached_interpreter_with_fixedpoint |
| static_nonzero | 16 | 1 | 96.000x | 3.703 | 0.185150x | cached_interpreter_with_fixedpoint |
| static_nonzero | 2,048 | 1 | 12288.000x | 3.754 | 0.187700x | cached_interpreter_with_fixedpoint |
| static_nonzero | 65,535 | 1 | 393210.000x | 3.729 | 0.186450x | cached_interpreter_with_fixedpoint |
| independent_counters | 1 | 4 | 1.500x | 36.051 | 0.450638x | compiled_or_analytical |
| independent_counters | 16 | 64 | 1.500x | 35.885 | 0.028035x | compiled_or_analytical |
| independent_counters | 2,048 | 8,192 | 1.500x | 36.415 | 0.000222x | compiled_or_analytical |
| independent_counters | 65,535 | 262,140 | 1.500x | 36.505 | 0.000007x | compiled_or_analytical |
| epoch_feedback | 1 | 4 | 1.500x | 14.818 | 0.185225x | compiled_or_analytical |
| epoch_feedback | 16 | 64 | 1.500x | 203.909 | 0.159304x | compiled_or_analytical |
| epoch_feedback | 2,048 | 8,192 | 1.500x | 26607.395 | 0.162399x | compiled_or_analytical |
| epoch_feedback | 65,535 | 262,140 | 1.500x | 838099.167 | 0.159857x | compiled_or_analytical |
| sparse_memory | 1 | 3 | 2.000x | 3.013 | 0.050217x | memoized_repeated_pure_job |
| sparse_memory | 16 | 83 | 1.157x | 3.028 | 0.001824x | memoized_repeated_pure_job |
| sparse_memory | 2,048 | 10,253 | 1.198x | 3.070 | 0.000015x | memoized_repeated_pure_job |

CPU/FPGA time below 1 favors the CPU. The CSV also includes engine time with three dispatch clocks, all three hardware repeats, CPU variation and the selected method. No aggregate speedup is computed across these hand-selected workloads; quiet and changing-state cases are deliberately kept separate.

## Functional and timing evidence

- **3,049 v5 request/reply records** establish the actual old-image baseline, including the lossless stream. The v6 legacy path reproduces the useful state and original timing for all 19 measured cases.
- **14,114 v6 request/reply records** cover both 1,599-command core campaigns, the 6,028-command paired benchmark, nine application/regression configurations and cleanup. Every reply matched the independent Rust reference byte for byte. Cross-mode and cross-version audits independently matched final node values, epochs, publication behavior, queues and cursor state.
- A separate real client application delivered and mathematically checked **100 ordered frames** through six full-queue stops. The 16-frame lossless feedback sequence matched v5 and v6 legacy exactly, including all node values, event masks, epochs and generations.
- Icarus and XSim both passed the fast, legacy, full benchmark and scheduler-safety suites with independent elapsed-clock assertions: actual clocks equal three dispatch clocks plus the published kernel-counter delta. Icarus additionally passed UART timeout/recovery, complete RAM patterns, maximum-length runs, the 4,042-command routing sweep and 316-command lossless-resume regression. Fourteen Rust tests, formatting and strict Clippy passed.
- Six deliberately unsafe scheduler variants were detected: missing write invalidation, ignored temporal dependencies, assumed output stability, synthetic/RAM cache confusion, missing commit invalidation and ignored cursor/step guards. These finite negative controls increase confidence; they are not exhaustive formal proof.
- Final routing passed **53.61 MHz against 50 MHz**, with zero routing warnings, one clock domain and only the reviewed clock/UART pins. Bitstream assembly/readback and source/netlist/FASM/binary bindings passed. Volatile JTAG startup was HIGH; no flash was written. The board was left in clean reset state.

Mapped resources are **9,178 registers, 35,543 LUT primitives, 1 DSP48E1, 32 RAMB36 and 99 RAM32M**, with one BUFG. Compared with v5, this adds 127 registers, 1,535 LUT primitives and one DSP while retaining the same memory capacity. The DSP supports batched bookkeeping. These are mapped counts, not routed slice occupancy or power measurements.

## Failed candidate and corrections

The first optimized candidate routed at 47.51 MHz and was rejected before assembly/programming. Its critical path ran from operand comparisons through the combined any-work decision into the state register. Moving the decision behind registered execution flags and merging no-work commit into the ALU stage preserved the same cycle savings and produced the final 53.61 MHz result. The clock target was not relaxed. The failed candidate is archived.

A CPU memoization test was initially scoped inside an export helper and was not discovered. The test inventory caught this; it was moved to the proper test module and the final run explicitly reports all 14 tests, including memoization. Strict lint checks also passed. An initial network-path executable launch stalled; the unchanged, SHA-verified local v5 executable was used for the successful physical baseline. No failed or partial run is counted as passed evidence.

## Meaning and remaining limits

This answers whether useful core improvements can be tested before PCIe: **yes**. Real changing-state FPGA latency improved by 1.5x, and sparse-memory scans by approximately 1.2x, without transferring the timed inputs over UART. It does not establish that this core beats optimized desktop software.

The fixed 160-byte UART reply alone needs about 13.9 ms at 115200 baud, plus about 2.1 ms for a request. It hides small kernel gains in normal control/report traffic. All raw packet wall timings are preserved, but they exclude oracle computation performed before sending and are not complete application timings. PCIe could reduce transfer overhead; it would not by itself make these node operations faster.

Workloads are synthetic or host-fed and fit the 128 KiB retained state. There is no concurrent live ingress, external DDR/PCIe/DMA/GPIO adapter, SLAM application or model-training demonstration. Node edges still delay one logical tick. Configuration commits retain explicit new-activation semantics, including accumulator triggering. Full-trace benchmark outputs are discarded in sink mode; exact stream preservation is tested separately. CPU and FPGA power/energy were not measured in this revision. The earlier rejected vectorless estimate is not revived. No general processor, energy, novelty or GPIO-only scaling claim follows.

All 149 files of v5 were backed up and hash-verified before work. Earlier experiments and papers remain preserved. Original source and ready-to-run binaries are included; distribution licensing is still undecided. See README.md, the packet/optimization contract, CSV/JSON results, raw logs and the complete artifact inventory for reproduction. Build uses the same pinned Yosys/openXC7 toolchain as v5 and a conservative -1 timing database for the vendor-listed -2 device. Finite physical/simulation evidence and open-tool timing are not vendor signoff or formal equivalence proof.

Final bitstream SHA256: `636bb7abc4fd6c27bae2a5730faac54d854b3a4a072867726cba1fc8f8c0a99e`.
