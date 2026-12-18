# Four-context MCPU pipeline (v8 candidate4)

Implementation and validation are in progress. V7 remains loaded. No v8 physical result is claimed.

The change interleaves four independent retained histories through a shared 16-node graph. It preserves the original single-context execution path. Each context has its own node outputs, operand history and logical epoch; graph configuration and the 32 memory banks are shared. Cross-context node references are not supported.

The five stages issue a memory read, select operands, detect relevant changes, conditionally execute, and commit. Four independent contexts permit an issue each clock without reading a context's previous state before it commits. This improves throughput for independent streams; it does not remove a single stream's feedback dependency or the five-clock row latency.

A run uses round-robin contexts and a uniform memory-row stride modulo2048. There is no concurrent external input during a run. Data are resident in 32x2048x16-bit block RAM (128KiB). No DDR, DMA, PCIe, or external memory controller is implemented. UART configures the experiment and retrieves results outside the measured kernel.

## Commands

Packets retain the 24-byte request and 160-byte response layout. ABI10 replies identify as MCN8. All multibyte fields are little-endian. All unspecified argument bytes must be zero. Legacy opcodes0..9 retain their computational behavior; the ABI header and formerly reserved response bytes have changed.

| Opcode | Operation | Arguments |
| --- | --- | --- |
| 10 | Interleaved RUN | count:u16 at0; stride:u16 at2; first row:u16 at4; first context:u8 at6 |
| 11 | Four-clock-issue control RUN | Same as10 |
| 12 | Read context node | context:u8 at0; node:u8 at1 |
| 13 | Read context epoch | context:u8 at0 |
| 14 | Clear context histories and outputs | All zero; queue must be empty |
| 15 | Diagnostic RAM fill | seed:u16 at0; row stride:u16 at2 |

RUN count must be1..65535, memory stride and row0..2047, context0..3. RUN flags bit0 forces evaluation and bit1 sinks notifications instead of queuing them. Other flags are invalid. Full evaluation does not itself create a semantic change or publication. Other new commands require flags0.

The diagnostic fill writes every bank and row as ((seed+row*stride) mod65536) XOR ((bank*1237) mod65536). It is benchmark setup, not a demonstration of external input bandwidth, and is excluded from kernel clocks.

Response byte155 tags the last popped frame with context0..3 or4 for the legacy stream. Byte156 reports the next context; byte157 reports the last explicitly read context. A context frame carries its local epoch. Global tick and epoch counters aggregate all commits. There is no row/job tag; the host retains the run descriptor.

FIFO capacity remains16 frames. Each in-flight row reserves a credit, even if it eventually emits nothing. A partial RUN drains already-issued rows before returning status5. The host drains notifications and resumes with the returned remaining count, row and context. Context clearing returns busy status3 when frames remain queued. Configuration commit invalidates histories for all contexts while retaining their outputs and epochs. Context clearing increments the shared configuration generation and invalidates legacy caches but preserves legacy outputs and global counters.

## Evaluation scope

For uninterrupted sink runs the intended kernel counts are N+4 for opcode10 and4N+1 for opcode11. Opcode11 is a four-clock issue control, not a fully serialized five-clock baseline. These formulas are checked against elapsed simulator clocks, and remain hypotheses for physical v8 hardware until programming and measurement complete.

The separate saved v7 dense64 physical baseline is258 kernel clocks. A successful v8 experiment must compare the same input rows, graph results and notification masks, with local context epochs accounted for. Do not equate comparison against the new opcode11 control with comparison against the previous bitstream.

Acceptance requires source-bound host tests, Icarus and XSim functional checks, detected deliberate faults, mapped clock/memory/port audits, and final routed timing of at least50MHz before volatile programming. Rejected candidates are retained. No flash writes are authorized by the programming script.

This experiment alone establishes no CPU-system speedup, energy saving, external memory throughput, DDR5 compatibility, or universal performance advantage. CPU enhancement needs an application benchmark with input/output and setup costs included.
