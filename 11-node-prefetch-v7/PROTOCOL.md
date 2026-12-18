# v7 implementation: wire ABI9 / MCN6

Little-endian integers. UART1152008N1. One outstanding command; wait for the full reply before sending another. No native pointer or imported-code execution. Packet parsers reject unknown settings instead of silently interpreting them.

Request24bytes: A5 5A at0..1, version9 at2, opcode3, sequence4, flags5, 16argumentbytes6..21, CRC16-CCITT-FALSE at22..23 (polynomial1021, initFFFF, no reflection, over bytes2..21).

Reply160bytes: magicMCN6 at0..3, echoed sequence4/opcode5, status6, version9 at7. CRC over0..157 at158..159. Bytes155..157 must be zero. The fixed reply is an inspection/control envelope, not a variable-length compressed wire protocol. The publication mask identifies useful prepared data inside it.

| Offset | Width | Meaning |
| --- | --- | --- |
| 8 | 4 | Completed logical epoch |
| 12 | 4 | Active configuration generation |
| 16 | 8 | Completed ticks since reset |
| 24 | 8 | Node evaluations/captures |
| 32 | 8 | Semantically redundant node visits |
| 40 | 4 | Published frames, including diagnostic sink |
| 44 | 1 | Queue occupancy, 0..16 |
| 45 | 2 | Last successfully popped node mask |
| 47 | 4 | Popped frame epoch |
| 51 | 4 | Popped frame configuration generation |
| 55 | 64 | Sixteen u32 popped values, node order; use only masked entries |
| 119 | 4 | Last memory/node read value |
| 123 | 8 | Actual tick-kernel execution clocks; variable in fast mode, six per tick in legacy mode |
| 131 | 4 | Full-queue stop/blocked-command count |
| 135 | 4 | Active memory-bank read mask |
| 139 | 2 | Remaining ticks after last accepted run, including partial stop |
| 141 | 2 | Next source-row offset for lossless resume, modulo2048 |
| 143 | 8 | Logical ticks advanced by quiet batching |
| 151 | 4 | Logical source phases skipped |

Commands (argument offsets below refer to the16-byte argument area). All unused arguments and flags must be zero. Unknown fields fail closed.

| Opcode | Action | Arguments |
| --- | --- | --- |
| 0 | Query | All zero |
| 1 | Reset | All zero; clear128KiB RAM and all graph/queue state |
| 2 | Stage node | id:u8 at0, op:u8 at1, sourceA:u8 at2, sourceB:u8 at3, nodeflags:u8 at4, mask:u32 at5, immediate:u32 at9 |
| 3 | Stage memory window | bank:u8 at0, row:u16 at1; bank<32,row<2048 |
| 4 | Commit | All zero; atomic shadow activation, retain outputs/memory/queued frames |
| 5 | Write memory | bank:u8 at0,row:u16 at1,value:u16 at3 |
| 6 | Read memory | bank:u8 at0,row:u16 at1 |
| 7 | Execute ticks | count:u16 at0 (1..65535), step:u16 at2 (<2048), synthetic seed:u32 at4, synthetic shift:u8 at8 (<16), initial source-row offset:u16 at9 (<2048) |
| 8 | Pop frame | All zero |
| 9 | Read node | node:u8 at0 (<16) |

Execute flags: bit0 diagnostic full evaluation, bit1 diagnostic sink, bit2 dense synthetic source, bit3 sparse synthetic source, bit4 legacy six-clock schedule. Bits5..7 are invalid. Bits2and3 together are invalid. With neither, data come from retained memory. Dense value=(seed+bank*257+(upcoming_epoch>>shift)) modulo65536. Sparse changes only bank(upcoming_epoch AND31), retaining the other source registers. These modes are explicitly synthetic and not a measurement of UART/DDR/external input bandwidth.

Statuses:0success,1badCRC,2badversion/metadata/opcode/arguments,3busytransport,4partialpackettimeout,5fullqueue,6emptypop. Status5may include committed ticks; it is not a rollback. Status1/2andemptypop do not mutate exposed engine state. A full queue can prevent the run from starting; in that case the previous remaining count is retained, and completed-tick counters reveal that no progress occurred. The client should drain before retrying rather than treating stale remaining/cursor as a new run result. Client.execute_lossless and CLI tick commands automatically drain and resume using the returned cursor; the low-level transact interface exposes partial runs. Serial bytes sent while waiting for a reply are unsupported, rather than a concurrent streaming channel.

Within the engine, a non-reset command takes three request/validate/dispatch clocks plus its worker states. A tick command takes3+6*completed_ticks clocks in the standalone valid/ready harness. RAM reset takes2048clear clocks in addition to command dispatch. Memory read adds two worker clocks. Transport adds byte reception, CRC, serialization and implementation handshake clocks. The external oscillator is nominal50MHz and is not independently calibrated.

The CLI takes integer-only .mcpu command files: node/window/memory/commit/tick/drain/query/readnode/reset as shown in examples/. It resets before --run, making a file reproducible; Client.transact is available for persistent dynamic sessions without resetting. Scripts are bounded configurations, not a compiler for arbitrary host expressions. Native control workers can be written in other languages by implementing this packet contract. No undocumented engine structures are required.

Offline workers under tools/ read saved artifacts and emit reports; they do not contact or program the device. build.sh runs the pinned Yosys/openXC7 flow, and explicitly checks the routing JSON meets50MHz because router exit0alone does not guarantee timing. program_nodes.tcl is volatile-only and targets DigilentXXXXXXXXXXXX/xc7k325t_0. Run all gates and bind hashes first. The legacy board clock/UART constraints remain G22/B20/C22; no extra GPIO is driven.
## V6 execution and cache contract

Node edges remain delayed by one logical tick. Fast mode changes elapsed hardware clocks, not graph ordering. The diagnostic kernel counter excludes the three command dispatch clocks. Source-stage skips count logical phases, not literal RAM transactions or energy savings. Bulk ticks are a subset of completed logical ticks.

Memory writes, configuration commits and reset invalidate source/quiet caches. Synthetic capture invalidates memory reuse. Quiet batching requires a settled output graph, fixed retained-memory row, step zero, no enabled used-epoch or always-triggered temporal dependence, and compatible queue capacity. No live concurrent ingress is allowed during a RUN. Full queues preserve tick-boundary stop and cursor resume.

COMMIT is a new activation, invalidates dependency state and can trigger an accumulator once even when operands are equal. It is not an idempotent metadata edit. Timing sources refer to logical epochs; these are not wall-clock timers. Attach asynchronous writers or real-time scheduling only with explicit invalidation and scheduling contracts.

## V7 prefetch lifetime and timing

The wire layout, operation set, flags and functional graph contract remain ABI9/MCN6. Use the v7 CLI for exact cycle-oracle checks; v6's high-level packet/Client contract remains usable, but its predicted fast-mode cycle counts differ.

Retained-memory fast runs with active banks, nonzero step and another tick remaining can read the next row during current EVAL. A valid BRAM-output cache can survive a queue stop and be consumed by a later RUN at the matching offset. Held values retain the committed logical row, so switching to sparse synthetic sources preserves the unmodified banks. A direct memory-read command invalidates the BRAM-output cache because it overwrites a BRAM output. Memory writes, configuration commit and reset invalidate both cache interpretations. Rejected commands do not mutate this state. Staging configuration does not activate it.

Source-phase skips include overlapped LOAD/CAPTURE phases, not just reused held rows. They are not a count of physical BRAM reads or watts. Initial cold active ticks can still take six kernel clocks; subsequent changing ticks can take four. Registered no-work completion can remove one clock; quiet batching has its existing guarded meaning. The three engine dispatch clocks, request reception and reply transmission remain outside the kernel counter.

## Additional numeric script commands

`readmemory BANK ROW` issues opcode6, updates the read-value reply field, and has the cache effect described above. BANK<32 and ROW<2048.

`runpart COUNT FLAGS STEP SEED SHIFT CURSOR` issues exactly one RUN, leaving a partial run stopped if the queue fills. COUNT1..65535, FLAGS0..31 with bits2/3 mutually exclusive at the protocol layer, STEP/CURSOR0..2047, SEEDu32, SHIFT0..15. It does not automatically drain or resume. Existing `tick COUNT FLAGS STEP SEED SHIFT` retains the complete-and-drain/resume worker behavior. These commands are numeric translations to existing reviewed wire operations, not host-code evaluation.
