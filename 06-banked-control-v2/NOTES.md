# Bank-parallel memory/control experiment v2

Status: physically programmed and tested, 2026-10-26. See [RESULTS.md](RESULTS.md) and [V1-COMPARISON.md](V1-COMPARISON.md). New32-bank design uses42.33x fewer compute cycles on five equivalent prior-FPGA workloads. The PC wins23/24 matched cases; the remaining nominal2.5% FPGA margin is near parity. Volatile JTAG only; no flash writes. Prior v1 backup is ../backups/before-banked-v2-20261026-182256 (101 files hash-verified).

## Architectural hypothesis and changed scope

32 independent 2048-word unsigned-16-bit memory banks retain 128 KiB total. Each bank owns its sum, sum of squares and nonzero count and compares incoming data with retained values. All32 banks can accept one value concurrently every three clocks. At a frame barrier, hardware reduces the32 local summaries into16 overlapping configured regions and evaluates sum thresholds/statistics-change reporting. The three-cycle schedule passed both RTL simulators, final50MHz routing gate and exact physical counter checks.

This is a new architectural suggestion consistent with the retained-state objective. Regions are unions of complete banks, rather than v1's arbitrary unions of256 tiles. Bank membership masks and region thresholds/reporting rules change at runtime. Factoring aggregation by bank is valid because these operators are additive; it does not establish arbitrary dependent-computation acceleration. The CPU competitor uses the same bank factorization, not v1's per-cell region updates. Within-bank ordered writes are preserved. Between banks, updates commute until publication. No general ISA, timer/GPIO operators, PCIe or external DDR interface.

## Workloads and measurement boundaries

RUN clears all bank values/previous published state before timing, retains maps/rules, and produces synthetic snapshots or addressed per-bank updates. Each input beat contains32 bank-specific values. Default2048 beats cover65,536 cells. Addressed updates use a per-bank bijection and permit repeated-address adversaries. Snapshot patterns include dense changes, selective changes, unchanged data, all zero, and full u16 peak/return to zero. Seeds, maps and exact source equations are in Rust model.rs and RTL. These are synthetic data, not recorded sensor workloads.

Compute timing includes input generation, RAM reads, compare/update, region reduction and publication: (3*beats+49)*frames clocks. At nominal50MHz this schedule has an asymptotic533.333million16-bit observations/second; this is a schedule-derived ceiling, not measured external-interface bandwidth. Initialization, full raw-memory checker, UART and configuration are outside compute time. The checker scans every cell in32 parallel banks independently of update history, recomputes each bank's three metrics, and compares them against retained bank summaries. A deliberately injected bank-summary fault must be detected. Raw cell reads provide additional placement checks; sums/squares alone cannot prove all possible memory contents.

CPU traces are constructed before timing; allocation/reset and correctness checks are excluded. The native Rust incremental CPU retains per-bank summaries, skips equal16-cell chunks, reduces configured bank summaries per frame, publishes statistics/threshold reactions and folds the same diagnostic trace. Eight>=50ms trials/case, median/min/max reported. State and emitted counts are checked against a separate region-first full raw-memory oracle. Single CPU thread; no affinity/frequency lock. Separate component measurements; neither end-to-end acceleration nor energy. This 128KiB experiment does not exceed PC cache. Matched beyond-cache capacity would require external memory; no CPU-only large case will be represented as matched hardware evidence.

## Version5 wire contract

The UART front end derives from our previous bounded stop-and-wait debug transport. Commands24bytes: A5 5A,version05,opcode,sequence,flags,args16bytes,CRC16-CCITT(initialFFFF), little endian CRC over bytes2..21. Replies640bytes: MCB2,sequence,opcode,status, then retained metadata/region records, CRC over0..637. All input validates before mutation. Bad CRC1,invalid/version2,busy3,interbyte-timeout4; success0. Partial prefix finder is not a general UART noise proof. Reports remain fixed debug snapshots, not packed event transport.

Opcodes:0query;1reset;2set bank mask (arg0bank0..31,arg1..2mask);3set region (arg0region0..15,arg1mode0..3,arg2..9threshold64);6atomic single-cell write(arg0..1global16-bit address,arg2..3value);8RUN;9raw cell read(arg0..1address). All unused arguments/flags must be zero. Config edits immediately rebuild/publish summaries over retained memory; no shadow config or BEGIN/END transactions in v2. A single write publishes atomically after verification. Stop-and-wait prevents concurrent edits while RUN is active.

RUN flags bit1=snapshot,bit2=deliberate final-bank0-summary fault. Args0..1frames1..128,2..3beats1..2048 (zero means2048),4change-shift0..16,5pattern0..4,6..9seed32. Pattern0base=(global_address*17 mod65536) XOR seed_low16. Pattern1base+(frame+1)*31 mod65536; snapshot positions outside low-shift-bit equality retain prior values. Pattern2FFFF on even frames / zero odd;3zero;4alternatingzero/FFFF by beat index, using repeated addressed row. Snapshot row=index; addressed row=((frame*beats+index)*40503+seed)mod2048 except pattern4 seedmod2048. Partial snapshots are permitted by an explicit beat count; current matched snapshot cases use all2048 beats.

Response positions match v1's documented record layout where applicable: epoch8,generation12,compute_cycles16,verify_cycles24,accepted32,changed40,trace60,logical_emitted64,event/rising/falling72/74/76,errors78,readvalue/address80/82,seed84,frames88,updates90,pattern92,shift93,flags94,error_marker95(FFnone/0mismatch; not a bank index);16records at96,32bytes each(sum64,squares64,nz32,cells32,threshold64). Packed rules616,high620. Offsets48,56,608,622..637 reserved zero. Byte7zero; no open epoch. Config and writes increment publication epoch. RUN resets epoch/trace/compute/state while preserving configuration generation. Fault injection modifies internal bank0sum after final publication, so the checker detects the fault while published region records describe the pre-fault result. Next RUN/reset clears that diagnostic corruption.

## Reproduction

Original Rust/Verilog source; no new upstream RTL imported. Existing installed openXC7 tools and pinned databases from prior reports are used. build.sh stages at /opt/mcpu-banked-v2-r2, performs Yosys check-assert, nextpnr at50MHz with explicit JSON timing gate, assembly and bitread. Router exit status alone is insufficient. No bitstream is accepted after timing failure. Windows Vivado provides independent XSim and volatile JTAG programming; synthesis/implementation licenses remain unavailable. Only original reviewed clock/UART pins are constrained.

Host --fixtures FILE generates reference snapshots, --bench FILE measures CPU, --hardware COM5 RAW_JSONL runs physical comparisons and preserves raw bytes before assertions. Offline Python workers may decode/plot saved results; Rust remains host/core. Parameterized RTL tests use full32x2048 hardware dimensions. Distribution licensing remains undecided.
The first routed two-cycle version estimated48.38MHz and failed the50MHz gate; it was never assembled or programmed. Its immutable source/netlist/logs remain in the r1 build directory and saved alternative capsule. The revised lane registers candidate values and squared operands before update, and uses exact local widths27-bit sum,43-bit squared sum,12-bit nonzero count (2048 words/bank). Full-grid ABI remains64/32-bit. This explicit extra stage changes the expected compute formula; fresh fixtures and both simulators passed the revised values. No failed timing constraint is waived.

Snapshot CPU candidates include full-bank recomputation (including retained-memory copying) in addition to incremental chunk-skipping. Both methods have complete intermediate grid/statistics/threshold-state checks against a region-first oracle before timing. The report selects the faster measured CPU method per case, an optimistic CPU envelope rather than a deployed selection policy.
Interactive Windows commands: `mcpu-banked-check.exe --query COM5`, `--read COM5 ADDRESS`, `--write COM5 ADDRESS VALUE`, `--map COM5 BANK MASK`, `--rule COM5 REGION MODE THRESHOLD`. Integers are unsigned decimal or0xhex, bounded by the wire contract; no expressions execute. Responses validate CRC/magic/sequence/opcode/status before printing committed state. All memory/configuration is volatile.
## Concurrency boundary

The32 lanes have separate RAM and arithmetic, but the current autonomous controller broadcasts one row schedule to all banks. Values differ by bank. This is a synchronized32-value input beat, not32 independently addressed asynchronous request queues or a full crossbar. Atomic CPU writes select one bank/address. The throughput tests therefore establish behavior for this explicit input contract only.

```mermaid
flowchart LR
  I[Internally generated 32-value beat] --> L[32 RAM and compare/update lanes]
  L --> S[32 retained bank summaries]
  S --> R[Configured region reduction at barrier]
  R --> O[16 region summaries and threshold events]
  C[CPU configuration] --> L
  C --> R
  O --> C
```
## Final validation and artifacts

612 physical requests across primary554 and maximum-length58 campaigns,56 autonomous runs,782frames,43,329,216 observations. All55normal runs matched the independent raw-memory oracle; one deliberate bank-summary fault was detected. Both RTL simulators passed553enginecommands from554fixtures (bad-CRC fixture is transport-owned); final UART14transactions and two-pattern exhaustive RAM131072rawreadchecks passed. FourRusttests,formatting and strictClippy pass. Eight rejected commands preserved state. Final query/read after cleanup returned zero errors and zero retained data/configuration.

Final bit SHA256 f3beda85d6eaeda7932bbc7f61c9a97b05b3d8ddff79cd4e7dadc61c2b4df9ed. Open-route final estimate50.93MHz PASS50, not full vendor signoff. artifacts/BUILD-SHA256SUMS binds exact RTL/XDC/mapped netlist/FASM/image; compressed netlist/FASM included. Raw evidence and build/program/test logs in logs. CPU measurements include39scalar-reduction candidates,39dense-mask candidates,9packed shared-row candidates;87records over24workloads, each8trials. Separate sources for older CPU variants preserved in alternatives. Best measured candidate per workload is an optimistic CPU envelope, not a deployed selection policy. CPU --bench measures current39candidates, --bench-packed the9shared-row cases. --long and --long-fixtures exercise four128-frame runs plus config/query/reset (58requests); primary fixtures remain554.