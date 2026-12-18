# Dirty-state v3 physical results

692 recorded requests and 112 autonomous runs covered 1006 frames and 43,422,400 accepted values. All 111 normal runs matched the independent raw-memory Rust reference; one deliberately corrupted bank summary was detected. 8 rejected commands preserved exposed state. The host compared every reply byte including CRC. Offline decoding independently verifies CRC, metadata, counter equations and matched control results.

Fourteen matched groups compare dirty/full rebuilding and gated/ungated controls with identical maps, rules, thresholds, inputs and publications. All512 region-record bytes, accepted/changed counts, trace, logical publication counts and checker results agree within each group. Diagnostic control modes run on the same physical image; they are our internal architecture controls, not CPU competitors.

| Input | Active-bank mask | Pattern | Dirty/full cycles | Dirty/full bank visits | Compute speedup | Full-mode read-enable ratio |
| --- | --- | --- | --- | --- | --- | --- |
| snapshot | 0x00000001 | 1 | 456/580 | 4/128 | 1.272x | 145.00x |
| snapshot | 0x80000000 | 1 | 456/580 | 4/128 | 1.272x | 145.00x |
| snapshot | 0x01010101 | 1 | 468/580 | 16/128 | 1.239x | 36.25x |
| snapshot | 0x55555555 | 1 | 516/580 | 64/128 | 1.124x | 9.06x |
| addressed | 0xffffffff | 0 | 388/388 | 128/128 | 1.000x | 6.06x |
| addressed | 0xffffffff | 1 | 388/388 | 128/128 | 1.000x | 6.06x |
| addressed | 0xffffffff | 2 | 324/388 | 64/128 | 1.198x | 6.06x |
| addressed | 0xffffffff | 3 | 260/388 | 0/128 | 1.492x | 6.06x |
| addressed | 0xffffffff | 4 | 388/388 | 128/128 | 1.000x | 6.06x |
| snapshot | 0xffffffff | 0 | 292/388 | 32/128 | 1.329x | 6.06x |
| snapshot | 0xffffffff | 1 | 388/388 | 128/128 | 1.000x | 6.06x |
| snapshot | 0xffffffff | 2 | 388/388 | 128/128 | 1.000x | 6.06x |
| snapshot | 0xffffffff | 3 | 260/388 | 0/128 | 1.492x | 6.06x |
| snapshot | 0xffffffff | 4 | 292/388 | 32/128 | 1.329x | 6.06x |

## Interpretation

Dirty-bank tracking reduces only the summary work invalidated by actual changes. A single changed mapped bank needs4bank visits across4frames versus128for full rebuilding; unchanged zero data eliminates all128visits. On the tested small16-beat zero traces, timed compute improves388to260clocks(1.492x); unchanged nonzero snapshot traces improve388to292(1.329x). Dense changing cases retain the full bank work, with no cycle benefit. Active-lane gating avoids touching inactive banks; the largest scheduled read-enable reduction is145x in the one-active-bank full-rebuild control. This is a count of read-port enables during compute, not145x speed or power savings.

The independent full checker is still enabled and scans65,536words/frame, costing4098clocks/frame outside compute timing. Initialization and fixed640-byte UART replies also remain outside compute. They greatly reduce or hide kernel-speed improvements in complete request latency. A full65,536-value zero snapshot saves only32summary clocks/frame from a scan that already takes6144input clocks. This revision does not solve the full-snapshot input-scanning bottleneck.

Mapped-netlist inspection confirms actual read-B enable control on all32RAMB36primitives, not merely an output-holding mux. Write-port enable remains constant1withwrite-enable controls, and global clock distribution remains active. Operand-register enables reduce captures; combinational and other circuit activity still exists. Adding cached bank state has resource costs. Neither operation counts nor vectorless estimates establish energy savings.

Configuration changes are dependencies too: membership edits rebuild from retained data, and threshold/rule edits re-evaluate current aggregates without unnecessary bank reduction. Physical tests include previously unmapped data becoming mapped, threshold crossings without new values, repeated writes/addresses, bank-boundary/raw readback, selective valid lanes and maximum128-frame runs. This remains a bounded additive engine with a common row schedule, not arbitrary asynchronous sources, a general ISA, timers or a full crossbar.

CPU package-energy telemetry is analyzed separately in CPU-ENERGY.md. Actual FPGA board/current power was not measured; the default unplaced/vectorless estimate was rejected. No FPGA/CPU energy-efficiency ratio, new desktop speed superiority or general resource-scaling claim follows. Previous v2 CPU comparisons and earlier papers remain preserved; this new control suite does not substitute for an equivalently optimized CPU dirty-region benchmark.
