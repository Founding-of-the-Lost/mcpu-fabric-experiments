from pathlib import Path
import json
R=Path(r'\\<NAS>\share\FPGA\node-fabric-v5');s=json.loads((R/'artifacts/results.json').read_text());a=json.loads((R/'artifacts/resource-audit.json').read_text())
text='''# Programmable MCPU node fabric: physical results

The first complete implementation of the declared v5 core contract is programmed and tested on the Kintex-7. Runtime CPU configuration selects node operations, connections, masks, constants, memory windows and publication behavior without rebuilding the FPGA image. This is a bounded framework implementation, not completion of every proposed peripheral, memory hierarchy or distributed-mesh integration.

## Implemented capability

Sixteen parallel 32-bit retained-state nodes select from32memory banks,16previous-tick node outputs,a constant,or the logical epoch. The32banks retain128KiB. Fifteen operations cover comparisons, Boolean filters, arithmetic, conditional selection, accumulation and logical-tick counters. Relevance masks suppress unnecessary candidate captures. Atomic shadow commits activate a new network generation. A16-frame FIFO returns tagged prepared values and stops safely before overflow; the CLI and reusable Rust client drain/resume using the exact source cursor.

Every node edge delays one logical tick. COMMIT is a new activation that invalidates all relevance caches; trigger-sensitive accumulators can fire once after commit even when their numerical input is unchanged. This is explicit activation behavior, not an idempotent configuration edit. Logical timers advance only while ticks execute. Runs are finite, up to65,535ticks, rather than an indefinite background peripheral scheduler.

## Physical evidence

6,301 complete request/reply records cover the primary campaign, six example configurations and final cleanup. Every reply matched the independent Rust raw-memory reference, including CRC, state, output values and counters. A separate reusable-client application delivered100frames and checked every value against direct mathematical expectations, without running the oracle in its execution path. Across those campaigns and the client application,140,153logical ticks completed. No physical mismatch was observed; this finite evidence is not an exhaustive proof.

The primary campaign has1,598commands,87valid/partial tick commands,8,719completed ticks and all15operations exercised. Twelve rejected commands preserved exposed state. Deliberate full-queue stops are tested separately from rejected metadata; partial runs commit completed ticks and report their remaining work/cursor.

All six configurations below used the same physical image:

| Configuration | Recorded commands | Completed ticks | What it demonstrates |
| --- | --- | --- | --- |
'''
labels={'sensor-filter':('Sensor filter','Masked changes, thresholds, delayed Boolean composition, accumulation'),'feedback-timer':('Feedback / timer','Retained feedback, logical timing, pulse detection and conditional output'),'memory-preparation':('Memory preparation','Parallel sums, differences, minima, masks and gated prepared values'),'max-ticks':('Maximum runs','Two65,535-tick runs: all16counters and all32memory sources, with row wrap'),'routing-sweep':('Routing sweep','All50sources into both ports of all16destinations:1,600selectable connections'),'backpressure-resume':('Lossless resume','100ticks and100frames, six full-queue stops, exact continuing source rows')}
for name,(label,meaning)in labels.items():
 e=s['examples'][f'example-{name}-raw'];text+=f"| {label} | {e['requests']} | {e['ticks']:,} | {meaning} |\n"
text+='''
The sensor example loads the raw value1, then257. Its configured low-byte mask treats both as1, so ticks5–8 produce no new output. A threshold change later causes publications at epochs9,10and11as the change propagates through the configured threshold, Boolean and accumulator nodes. The actual output log contains only four prepared frames, at epochs1,9,10and11. This demonstrates relevance handling and linked state, not a sensor-to-CPU system benchmark.

The reusable-client test independently checks100ordered source/counter frames through six full-queue stops, ending at source offset1700, queue occupancy0,600execution clocks and100completed ticks. It uses the public Client.transact/execute_lossless and Reply.entries APIs. Old queued frames carry their original configuration generation after commits. The final cleanup reset leaves zero counters, empty queue and no enabled memory banks; flash was never written.

## Matched relevance controls

Three same-image pairs use identical networks, inputs and final prepared results. Diagnostic full evaluation schedules otherwise redundant candidate captures. Accumulators preserve their semantic trigger behavior in this diagnostic mode.

| Input | Ticks | Filtered candidate captures | Full candidate captures | Capture-count ratio | Execution clocks, both modes |
| --- | --- | --- | --- | --- | --- |
'''
for name,c in zip(['Unchanged retained memory','All-source generated changes every4ticks','One-source-at-a-time generated changes'],s['control_pairs']):text+=f"| {name} | {c['ticks']} | {c['filtered_evaluations']:,} | {c['full_evaluations']:,} | {c['evaluation_ratio']:.3f}x | {c['same_cycles']:,} |\n"
text+='''
These are scheduled capture counts, **not speedups or energy ratios**. All nodes still visit the relevance logic on each tick, and each tick still takes six clocks in both modes. The global clock and input scan remain active. In the4,096-tick unchanged case,16candidate captures replace65,536, but both executions take24,576clocks and publish one logical frame. This directly distinguishes suppressed downstream work from unchanged total scheduling latency.

## Validation and implementation cost

- Both Icarus and XSim passed1,598fixtures/1,596engine commands, with91independent elapsed-clock assertions per simulator. Bad-CRC/version packets are transport-owned and do not reach the engine. Both simulators also passed the263-command maximum-length suite.
- UART simulation passed33transactions, including CRC/version rejection, partial-packet timeout and parser recovery. Standalone memory testing read all65,536locations after clear and passed131,072patterned writes and131,072patterned reads.
- Additional RTL suites passed4,042routing-sweep commands and316lossless-resume commands. Three syntactically valid injected defects—wrong arithmetic, missing configuration invalidation and corrupted output masks—were all detected.
- Ten Rust unit tests passed, including all1,280single-bit reply corruptions, CRC-valid illegal metadata, delayed feedback, accumulator side effects and cursor-preserving recovery. Formatting and strict Clippy passed. Host runtime validation is Windows only; Linux/macOS host runtime was not established.
- Final routed estimate50.75MHz satisfies the50MHz constraint, using the conservative-1database for the vendor-listed-2device. Source/netlist/FASM/bitstream bindings, bitstream structural readback and volatile JTAG startup HIGH passed. No force/timing-fail/constant-holdout overrides were used. Final routing has zero warnings; all registers/memories use the single reviewed clock domain and only clock/UART board ports are exposed.

'''
text+=f"Mapped resources: **{a['registers']:,}registers, {a['luts']:,}LUT primitives,32RAMB36,99RAM32M distributed-memory primitives,0DSP and1BUFG**. All32BRAM read-enable ports and all16candidate-register capture enables were audited as dynamic controls. LUT primitive totals exclude the separate RAM32M count and are not routed slice occupancy or power measurements.\n"
text+='''
## Failed hypotheses and corrections

The34.62MHz candidate was not assembled/programmed. Its measured critical path ran from command arguments through validation into global register enables. Registering validation improved the next routed result to48.52MHz, which was also rejected. That candidate's critical path ran from routing descriptors through the computed active-bank mask into retained source enables. A balanced bank-usage mask cached atomically at COMMIT produced the final50.75MHz result. The clock requirement was not relaxed. Both failed candidates are archived with sources and diagnostics.

The initial fixture reader used the wrong byte order and skipped engine transactions. This false pass was caught and excluded; byte order was corrected and an exact engine-transaction-count assertion added. A test log named routing.log later collided with an intermediate router log; that partial evidence was preserved as such, and the final build uses distinct pnr.log and test-routing.log files. The final timing/warning evidence is clean. Cursor review also identified that partial runs needed their exact next row offset; explicit initial/returned cursors and automatic client resumption were implemented and tested.

All90files from the previous v4 project remain hash-identical to the verified backup. Existing papers and earlier experiments are preserved.

## Limits

The tests use internally generated stress data or host-provided synthetic examples. They are not a SLAM application, physical sensor/robotics integration, model-training benchmark or real storage workload. The CPU loads this board's source memory through UART between runs; there is no concurrent live-data ingress during a run. A direct memory/peripheral adapter is needed to assess the original near-input/near-memory whole-system benefit without CPU transfer overhead.

External DDR, PCIe/DMA, USB-host drivers, GPIO reactions, wall-clock timers and multi-FPGA meshes are not implemented. Bank windows have independent starting rows but a shared run step, rather than independent asynchronous request queues. Operations and capacity are bounded by the published v5 contract. COMMIT activation semantics and one-tick edges must be respected by programs.

The fixed160-byte inspection reply still takes about13.9ms to serialize at115200baud, before request/handshake overhead. Publication masks identify prepared values, but wire frames are not variable-length compressed packets. Initialization, configuration, memory loading, verification and communication must be included for system latency. Nominal schedule-derived rates are not measured external bandwidth.

No FPGA watts/joules or new CPU-versus-FPGA speed comparison were measured for this architecture. Prior v4 CPU results concern a different fixed workload and cannot establish v5 superiority. More programmable routing has real area/timing costs; there is no evidence that GPIO count is the only practical scaling limit. The earlier vectorless power estimate remains rejected. No general acceleration, energy efficiency or novelty claim follows.

## Reproduction and artifacts

See README.md, ARCHITECTURE.md and PROTOCOL.md for programming and contracts. Sources, six .mcpu examples, dependency-free Rust client/CLI, standalone lossless application, packet logs, CSV/JSON audits, mapped netlist and both failed candidates are included. tools/verify_build.py binds preprogram evidence; tools/summarize_results.py independently decodes recorded results. All sources are original project code; distribution licensing remains undecided.

'''
text+=f"Final bitstream SHA256: `{s['bitstream_sha256']}`. Build uses pinned Yosys0.63+173/rev66306a8ca, nextpnr/openXC7rev0eae9fb and prjxray databasea8fd3f462b6af16775babe5f938d257fc7e2a097; Vivado2025.2provides XSim/JTAG. Open-tool timing and finite hardware tests are not full vendor signoff or formal equivalence proof. Exact bindings and complete inventory are in artifacts/BUILD-SHA256SUMS, PREPROGRAM-VERIFIED.json and FILE-SHA256SUMS.txt.\n"
import re
text=re.sub(r'(?<=\d)(?=(?:MHz|KiB|bit|byte|bytes|ticks|tick|nodes|node|banks|bank|memory|previous|operations|operation|frames|frame|sources|source|registers|register|LUT|RAMB36|RAM32M|DSP|BUFG|candidate|full|prepared|commands|command|fixtures|fixture|engine|independent|transactions|transaction|locations|location|patterned|single|logical|counters|counter|ordered|writes|reads|initial|unchanged|physical)\b)',' ',text)
text=re.sub(r'\b(all|All|both|Both|passed|cover|with|the|of|to|from|at|across|takes|and|include|into|only|including|through|about)(?=\d)',r'\1 ',text)
text=text.replace('Yosys0.63','Yosys 0.63').replace('Vivado2025.2','Vivado 2025.2')
text=text.replace('## Validation and implementation cost','![Capture suppression and unchanged scheduling](artifacts/capture-controls.svg)\n\n## Validation and implementation cost')
(R/'RESULTS.md').write_text(text)
print('RESULTS_REPORT_WRITTEN')