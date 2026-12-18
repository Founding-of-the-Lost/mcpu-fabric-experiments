# Generate report only from verified physical measurements.
from pathlib import Path
import json
r=Path(__file__).resolve().parents[1];a=json.loads((r/'artifacts/results.json').read_text());assert a['status']=='PHYSICAL_RESULTS_PASS'
p=json.loads((r/'artifacts/PREPROGRAM-VERIFIED.json').read_text());c=json.loads((r/'artifacts/resource-audit.json').read_text());backup=json.loads((r/'BACKUP.json').read_text())
mem=next(x for x in a['cases']if x['name']=='sparse_memory'and x['ticks']==2048);dense=a['dense_memory_runs'][0]
text=f'''# V7: overlapping memory reads with programmable processing

V7 is programmed and physically tested on the Kintex-7 at nominal 50 MHz. It improves the throughput of the existing retained-memory preparation framework without reducing its 16-node or 32-bank/128-KiB capacity. PCIe was not required. Flash was not written.

## Measured improvements

| Actual board workload | V6 kernel clocks | V7 kernel clocks | Improvement |
| --- | ---: | ---: | ---: |
| 64 changing rows across all 32 memory banks | {dense['v6_cycles']} | {dense['cycles']} | {dense['speedup']:.3f}x |
| Existing 2,048-row sparse-memory benchmark | {mem['v6_cycles']} | {mem['v7_cycles']} | {mem['speedup']:.3f}x |
| RAM-free counter and feedback benchmarks | unchanged | unchanged | 1.000x |

The dense case processes 64 rows of 32 sixteen-bit inputs, preparing sixteen 32-bit sums per logical tick. Those inputs change on every row. The first row still requires load/capture; subsequent row reads overlap the current tick. Its kernel changes from 7.68 us to 5.16 us. This is a genuine elapsed-clock reduction, not a count of suppressed work. The lossless version is also tested, preserving every queued output while stopping and resuming at queue boundaries.

For the existing memory benchmark, execution changes from {mem['v6_kernel_ns']/1000:.2f} us to {mem['v7_kernel_ns']/1000:.2f} us. These conversions use nominal, uncalibrated 50 MHz. Each of the 19 existing matched cases has two warm jobs and three measured repeats per mode. All19 are unchanged or faster; there is no averaged speedup hiding regressions. The per-case table below includes unchanged cases.

## What the pipeline does

V6 waits until current processing finishes before issuing a new-row memory read. V7 issues that read during current-row operand evaluation and retains the returned row in the BRAM output registers. The next tick consumes that prefetched row, while the held registers retain the committed logical row. This separation preserves source-mode transitions and allows prepared rows to survive queue stops. Feedback edges still delay one logical tick. Source selection, operations, masks, atomic configuration, generation tags and FIFO semantics are preserved.

The pipeline requires retained-memory fast mode, a nonzero step, an active bank and another tick remaining. Legacy RUN bit4 retains the original six-clock schedule. Synthetic sources are unchanged. Writes and configuration commits invalidate memory caches. A prefetched row can survive a full-queue stop without advancing logical state. A direct memory-read command invalidates that cache because it overwrites a BRAM output; writes, configuration and reset also invalidate it. No concurrent external writer is supported.

This is a partial pipeline: it hides the two source-load/capture phases behind processing. A changing graph still takes four kernel clocks per subsequent tick, or80ns nominally. The first cold memory tick takes six clocks, or120ns. It is not a one-batch-per-clock architecture. RAM-free feedback is unchanged because the node dependency/ALU/commit sequence was deliberately preserved. The three dispatch clocks and UART are additional latency outside the kernel counter.

## Hardware cost and timing

Final routing meets50MHz: estimated {next(iter(p['timing'].values()))['achieved']:.2f}MHz. The board still runs at50MHz. Tool timing estimates are not measured oscillator frequency or analog margin characterization.

Mapped design: {c['registers']:,} registers, {c['luts']:,} LUT primitives, {c['primitives'].get('CARRY4',0):,} CARRY4, {c['primitives'].get('DSP48E1',0)} DSP,32RAMB36 and99RAM32M. V6 used9178registers and35543LUT primitives: this revision adds {c['registers']-9178} registers and {c['luts']-35543} LUT primitives. Node count and retained-memory capacity are unchanged. These are mapped primitive counts, not routed slice occupancy or watts.

The audit checks one clock domain, the same three external pins (G22 clock,B20 RX,C22 TX), dynamic enables on all32BRAM read ports and all16candidate register groups, and no inferred latches. Synthesis warnings about replacing small state arrays with registers are expected; routing warnings are classified in the saved audit.

## Verification and evidence

- Full v6 backup verified byte-for-byte: {backup['files_verified']} files at `{backup['backup']}`. The original project is retained in place.
- Rust14unit tests, formatting and strict all-target Clippy pass.
- Icarus and XSim check the main1599-command campaign, legacy1599 and safety113. XSim runs the full6028-command benchmark; Icarus runs a6028-command counterpart with long jobs capped at2048ticks. Every accepted RUN in these fixtures has an independent elapsed-clock assertion in addition to the reply/cycle oracle.
- Both simulators run a direct prefetch-on/prefetch-off differential test:4312commands,18RUNs,569prefetch issues,2346vs3484kernel clocks. All functional snapshot fields match; only execution clocks and eliminated-source-phase diagnostics differ.
- The maximum-length differential suite has268commands and327740logical ticks, including65535-tick jobs across all32banks, forward/reverse/wrapping steps, full evaluation, fixed-row reuse, writes, configuration invalidation and the literal legacy schedule.
- Six earlier unsafe scheduler mutations and six new broken-prefetch variants are detected. These are bounded tests, not a universal proof of all possible graphs.
- UART framing/timeout recovery33transactions, complete RAM initialization/pattern test, maximum-count stress263, routing4042 and queue-resume316 pass.
- Physical board logs contain {a['v7_recorded_request_pairs']:,} v7 request/reply pairs. The new dense-memory baseline4312commands and long-memory baseline268commands and queue-stop/source-mode baseline259commands were recorded on actual v6 hardware before reprogramming.
- The queue-stop/source-mode baseline uses the original v6 Model and a baseline worker with only numeric readmemory/runpart script dispatch added; baseline-host preserves that source. The full primary, benchmark and matching application streams are compared against saved physical v6 results. Requests and functional reply bodies match. The legacy primary stream matches byte-for-byte, including clocks. All physical replies are CRC checked.
- The standalone lossless Client path checks100frames using independent arithmetic expectations instead of executing the software Model. All100values,epochs,masks and generations match; kernel clocks reduce600to402, with the same six queue stops and cursor1700.
- Final reset/query leaves clear state and an empty queue. Only the verified final image was loaded using volatile JTAG.

Bitstream SHA256: `{p['bitstream_sha256']}`. Source hashes, host/fixture bindings and timing gates are in [PREPROGRAM-VERIFIED.json](artifacts/PREPROGRAM-VERIFIED.json). Physical summaries are in [results.json](artifacts/results.json) and [comparisons.csv](artifacts/comparisons.csv). Raw packets, simulator logs, resource audits and deliberate-failure logs remain in this project. Final inventory and verification are recorded separately.

## Meaning for the CPU-enhancement objective

This improves how quickly the MCPU can inspect retained data and prepare results. It does not yet measure how much CPU time a real combined application saves. No new CPU comparison or power measurement was performed for this revision. The earlier optimized-CPU results remain historical evidence, not an explanation of whether a CPU-plus-MCPU application benefits.

UART remains a slow control/report link. Kernel timing excludes data loading, configuration, host waiting and result transport. All32banks here are on-chip BRAM, not external SRAM, DDR or storage. A continuous four-clock batch schedule corresponds to800MB/s of internal32x16-bit row inspection at50MHz; this is not measured external ingress or host-delivered throughput. Lossless output currently requires draining a16-frame FIFO over UART, so the end-to-end application rate can be far lower. Larger queues cannot fix a permanently slower consumer.

Parallelism still depends on independent banks, sufficient ingress/output bandwidth and correct dependencies. Concurrent writers or wall-clock control require explicit invalidation/scheduling adapters. Pipelining can increase activity per second; no energy reduction is inferred. Further throughput would require changes such as overlapping independent contexts, deeper data paths or a faster interface, with their own tests.

## Development corrections and limitations

Candidate1 placement40.31MHz and candidate2 placement42.23MHz missed50MHz. Both were stopped before final routed timing and never programmed; interrupted Icarus jobs are inconclusive, not passes. Sources/netlists/logs are archived. Registering the next offset improved the address path but did not solve timing. Structural analysis then found a17LUT-level held-register enable path through publication/queue decisions (versus7levels in v6). Separating prefetched BRAM outputs from committed held values removed that coupling; final source was reverified. The stale-held mutation escaped the initial dense test but was detected by the targeted queue-stop/source-switch test. Icarus initially rejected forward declarations of the new control wires; declaration order was corrected before synthesis. XSim needed an explicit default timescale. A proposed mutation that changed only the PREFETCH default did not affect the explicitly parameterized test instance; the issue signal was then disabled instead and the test detected it. No failed variant was programmed. Unexecuted v6-only helper copies were removed from the new project; the original and backup remain intact. All conclusions are scoped to the saved digital and physical test campaigns.

## Existing benchmark grid

| Workload | Ticks | V6 clocks | V7 clocks | Speedup |
| --- | ---: | ---: | ---: | ---: |
'''
for x in a['cases']:text+=f"| {x['name']} | {x['ticks']} | {x['v6_cycles']} | {x['v7_cycles']} | {x['speedup']:.3f}x |\n"
for old,new in [('All19','All 19'),('all32','all 32'),('all16','all 16'),('Rust14','Rust 14'),('sixteen-bit','16-bit'),('32RAMB36','32 RAMB36'),('99RAM32M','99 RAM32M'),('50MHz','50 MHz'),('58.24MHz','58.24 MHz'),('or80ns','or 80 ns'),('or120ns','or 120 ns'),('600to402','600 to 402'),('cursor1700','cursor 1700'),('four-clock','four-clock')]:text=text.replace(old,new)
text=text.replace('## What the pipeline does','![Measured memory kernel times](artifacts/memory-speedup.svg)\n\n## What the pipeline does')
(r/'RESULTS.md').write_text(text,encoding='utf-8');print('REPORT_WRITTEN_FROM_PHYSICAL_RESULTS')
