# Extended MCPU audit — 2026-10-26

The retained-state comparison bank has strong, mutually supporting correctness evidence: actual hardware tests, two RTL simulators, an unbounded formal proof of specified bank properties, mutation counterexamples, transport timing tests and a strengthened independent Rust checker. No functional FPGA mismatch was found in this campaign. One host decoder validation gap was fixed. This is not a certification of the complete proposed MCPU architecture or proof of whole-system acceleration.

The FPGA image remained unchanged throughout the audit: fc0f3a16b712f5b2652bb6bc072ed48f02a43ab1a1175d9d8376a9761489298f. Startup flash is unchanged. Current FPGA state is idle with stream-v2 loaded. Only host tests, formal annotations in separate audit copies and documentation changed. The exact source/artifact identities are in results/source-hashes.json.

## Physical evidence

The extended campaign completed6006 UART requests covering803200 valid input lane values in428.383232s, with zero unexpected responses or value mismatches. Requests include intentional invalid packets, which were required to return exact error statuses and leave all retained addresses unchanged. It transferred3991430 request bytes and586936 response bytes. This is a roughly seven-minute directed/random campaign, not a multi-day endurance test.

| Test | Coverage and result |
| --- | --- |
| Address/lane/bit transitions | All32 addresses x8 lanes x32 bits =8192 cases, each set and returned to zero. Exact expected events from a closed-form oracle as well as the independent model. PASS. |
| Mask semantics | All32 one-hot mask bits x32 input bits x8 lanes =8192 cases, both directions. Checks suppressed observations still become previous state. PASS. |
| Output packing | All256 lane bitmaps, including zero and all lanes; exact lane/value/order comparison. PASS. |
| Batch boundaries | Every legal count1..32. PASS. |
| Corruption |336 single-bit request corruptions across protected header fields, all lane bytes and CRC; all rejected with no state/reset commit. PASS. |
| Invalid fields | Every invalid byte-valued version, command, flag, address and count. Count0 and33..255 included. PASS. |
| Partial requests | Every prefix length2..1068 of a1069-byte maximum request:1067 boundaries, exact timeout response/sequence and periodic full-state checks. Magic-only/header-incomplete cases included; prefixes0/1 are finder states and are not claimed as timeout cases. PASS. |
| Soak | Four seeds1/FFFFFFFF/80000000/13579BDF,512 x32 updates per seed =65536 updates /524288 values. Random masks, bypass and reset changes, repeated addresses and sequence wrap. PASS. |
| Host buffering | Earlier suite delays reading while serial input buffering receives a full response. This is not an electrical flow-control/backpressure test. PASS. |

Original406-request suite and an additional320-request density grid also passed. After decoder hardening, another406-request integration replay passed. Combined physical totals across these distinct campaigns/replay:7138 requests and1086816 input lane values. Totals include repeated/deliberately structured values; they are not1086816 unique random states. These numbers do not include extra unrecorded or simulated trials.

Evidence: logs/hardware-audit.log, results/physical-audit.json, logs/density-grid.log, logs/post-hardening-hardware.log and results/post-hardening-hardware.json. The prior campaign is preserved in ../logs/hardware-tests.log.

## Formal result and its exact scope

Proven source: formal/bank_induct.v, identical to formal/bank_formal.v. It is the actual mcpu_bank.v with an audit-only ghost-state/property block inserted. Defaults remain the real eight lanes,32 addresses and32-bit values. No smaller parameter substitution and no input assumptions were used. A symbolic arbitrary address monitors all lanes; properties assert agreement with independent ghost history. The deployed bank source is unchanged and separately hashed.

The following hold for arbitrary input values,32-bit comparison masks, addresses, valid signals, bypass, reset and output-ready signals under synchronous two-state RTL semantics:

- Retained history corresponds to every accepted observation, including masked/suppressed observations.
- Retained validity clears on reset; first observations are published regardless of mask.
- Relevant lane bitmap and output-valid match configured comparison behavior.
- Published address and data match the accepted input.
- Output remains stable while blocked; reset overrides pending output as documented.
- Empty accepted cycles clear output-valid; ready follows the specified ready/valid contract.

Yosys0.63+173, Z3 4.15.5. Base cases0..2 PASS; temporal induction PASS (engine succeeds at step2), establishing the asserted invariants beyond a fixed simulated depth. Five cover conditions are reachable: publication, suppression, stalled output, simultaneous consume/produce and reset with a pending event. Cover log PASS; the saved cover-witness.vcd is the last emitted cover trace, while the log records all five.

Files: formal/base.log, formal/smt-induction.log, formal/cover.log, formal/properties.vh and formal/run.sh. The proof is of the comparison-bank RTL, NOT the UART/protocol FSM, synthesized netlist, toolchain, physical silicon, clock-domain metastability, power behavior, arbitrary reconfigured mesh or a SLAM algorithm. It assumes the specified initial register values and normal synchronous digital semantics; hardware tests are separate evidence for this particular loaded bitstream.

Proof development limitations are retained honestly: an initial12-step Z3 bounded exploration became expensive and was terminated; direct bit-blasted SAT induction hit a90-second solver timeout. Early attempts also required lowering newer Yosys clocked-check cells correctly. These were tool/strategy failures, not observed DUT counterexamples. Array-based SMT induction plus sufficient passing base cases then succeeded. No timed-out run is counted as a pass.

## Mutation sensitivity

Five deliberately broken audit-only bank copies each produced an actual assertion counterexample, not merely a compiler error or timeout:

| Mutation | Result |
| --- | --- |
| Remove first-observation publication | Counterexample in4s |
| Stop updating history when change is masked | Counterexample in13s |
| Overwrite output while stalled | Counterexample in13s |
| Ignore bit31 during comparisons | Counterexample in19s |
| Ignore reset | Counterexample in1s |

Sources, result logs and counterexample VCDs are in formal/mutations/. This checks sensitivity to these five bug classes; it is not proof that every possible erroneous implementation would be caught. Mutants were never loaded into the FPGA.

## Independent simulation and UART timing

The same60-request streaming scoreboard passed in Icarus Verilog14.0-devel and Vivado XSim2025.2, each checking13047 actual returned words and rejection/state-preservation behavior. This is the same suite through independent simulators, not120 distinct scenarios. Vivado's missing-timescale notices on delay-free synthesizable modules were reviewed; testbench timing is explicitly1ns/1ps. No DUT timing-delay behavior depends on an implicit module timescale. See logs/audit_xsim.log and ../logs/simulation.log.

Separate UART test:3072 valid frames cover every possible byte at peer dividers425,434 and443, four clock-relative start-phase offsets each; another frame checks recovery. The first timing-test version used accumulated relative delays, which did not guarantee all four absolute phases for each byte. Its testbench was corrected to anchor each start to a clock edge and rerun successfully; the initial log is retained separately. This models approximately +/-2.1% baud mismatch relative to divisor434. False starts and bad-stop frames are rejected. Independent bit sampling verifies all256 transmitter byte waveforms. Total3073 valid received frames /256 transmitted frames. See tb_uart_timing.sv and logs/uart-timing.log. These are ideal digital simulations, not measured analog noise/clock/temperature corner tests.

## Host audit and the correction found

Eleven Rust tests now pass, with cargo fmt and strict all-target Clippy on Windows:

- CRC16 known-answer vector123456789 ->29B1.
- Retained-state/masked-history and reversal semantics.
- Maximum1130-byte response decoding and all1130 incomplete prefixes.
- All9040 single-bit corruptions of a maximum response rejected.
-10000 arbitrary decoder input byte arrays, bounded sizes.
-10000 structured valid replies with varied record counts, bitmaps and data, checked exactly.
- Correct-checksum packets with illegal status/count/reserved/address/bitmap/index ordering rejected.
- Optimized CPU unchanged-row fast path agrees with the full reference model.

Audit found a validation gap: the standalone decoder allowed status0/accepted0, although successful requests must contain1..32 records. The whole-transaction checker already rejected it by comparing expected count, so prior physical checks were not false passes. The decoder now rejects it at its own boundary, with a regression test. No FPGA logic fix was required. The406-request hardware suite passed again after the change, with identical data counts and263 sparse output values.

The Rust tool has no third-party crates. Win32 COM access is an explicitly platform-specific adapter; only Windows was runtime-tested. The core model/decoder is safe Rust; COM configuration uses a small original FFI block. Final source and executable hashes are recorded. PowerShell may display native compiler stderr as NativeCommandError while the compiler exits0; explicit exit checks and passing test results, not that display wrapper, determine status.

## Performance re-examination

All five density datasets were physically supplied to the FPGA and every returned value was checked. Each dataset has2048 eight-lane updates /16384 scalar values and includes first-publication overhead. CPU times are medians of eight alternating-order trials per path, each at least50ms. Both consumers have equal order-dependent output digests; the CPU reference skips entire unchanged rows. Native release optimization, cached RAM inputs/prepared outputs, no allocation/transport included in component timings. Timer overhead is amortized over32 iterations. CPU was not affinity/frequency locked; min/max variation is saved in results/density-grid.json.

| Case | Returned values | CPU reference / prepared consumer | UART time |
| --- | ---: | ---: | ---: |
| Unchanged |256|8.039x|6.198s|
| Rare changes |264|7.878x|6.201s|
| Sparse |504|4.357x|6.291s|
| Mixed |2272|1.262x|6.965s|
| Dense |16384|1.023x (approximately equal)|12.324s|

Dense median difference is small and timing ranges overlap; do not treat1.023x as convincing general superiority. Dense responses are72320 framed bytes versus68416 request bytes, so this format expands dense traffic. The older25.6x component result used an8192-update trace with almost the same number of output values; the density grid uses2048 updates, making initialization relatively more significant. The measurements are different workloads, not conflicting repetitions.

The post-hardening replay of the older sparse trace measured10424.37ns reference versus407.16ns prepared, ratio25.603, close to the prior10442.79/407.41ns. Physical UART time remained24.499601s. These repeatability observations apply to that small synthetic consumer, not general CPU/GPU or whole-system acceleration.

The actual host-to-FPGA UART path is orders of magnitude slower than processing RAM-resident data directly on this CPU. Nothing in this audit establishes end-to-end speed superiority, energy savings,1000x system improvement, GPIO as the first bottleneck, or useful SLAM performance. The substantive positive result is correct retained-state filtering and reduced downstream information under sparse workloads, with a proven small digital core. A direct data-source interface/faster transport and a representative application are necessary for a practical acceleration claim.

## Reproduce and boundaries

- Existing loaded FPGA: artifacts/mcpu-hardware-check.exe COM5 --audit runs the extended physical campaign; COM5 --bench-grid runs the density sweep; COM5 alone runs the shorter suite. Binary is at ../artifacts/ relative to this report. Each run intentionally resets/changes retained test state. It does not program flash.
- Formal: copy formal/ to local Linux storage; run bash run.sh with the existing OSS tools. All commands fail on proof errors/timeouts. Mutation source/logs are preserved; mutations.sh reruns the five saved mutant sources and fails if a real counterexample is not obtained.
- Rust: ../host/verify.ps1 formats/checks/lints/tests/builds using the existing GNU Rust toolchain; -Hardware runs the shorter physical suite. More invasive topology/driver changes are not part of this audit.
- Bitstream, normal RTL and pin constraints did not change; this audit did not require a new FPGA image. Source/device binding remains the original verified SHA256 above.

Unproven: full protocol formal correctness, analog CDC/MTBF, electrical/thermal corners, long-term reliability, measured power/energy, external SRAM/storage scaling, maximum GPIO throughput, dynamic graph/routing, dependencies needed for SLAM invalidation, or application-level benefit. There is no finite physical campaign that removes these boundaries. The overall MCPU remains a research framework proposal; this implementation is a tested/proven comparison-bank building block with a diagnostic serial interface.

An application-level semantic boundary deserves explicit attention: state comparisons are relative to the immediately previous accepted observation, not the last value reported to the CPU. A mask change alone does not replay previously hidden fields. For example100 ->200 under maskFF can be suppressed; switching to maskFFFFFFFF and observing200 again remains unchanged. The caller must set the reset flag when a new interpretation requires republishing the current state. The protocol supports that operation and first-publication/reset behavior is tested and proven in the bank. Automatic dependency invalidation/replay is outside this prototype; it must be designed before claims about correct incremental SLAM or general computation reuse.
