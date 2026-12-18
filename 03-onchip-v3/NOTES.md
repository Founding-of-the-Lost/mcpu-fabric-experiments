# Autonomous on-chip MCPU experiment — 2026-10-26

Status: BUILT, PROGRAMMED AND PHYSICAL WORKLOAD MATRIX PASSED. No input values or intermediate results travel over UART during a run. The FPGA generates the workload, filters it, performs the downstream computation and checks its final state. UART starts runs and reads fixed-size summaries after measurement. The FPGA is currently idle with a clean passing result; startup flash is unchanged.

## What this experiment measures

An eight-lane synthetic source feeds the stateful comparison bank, then a single cached serial worker. Two modes use the SAME source, worker, clock, kernel, cache and result map:

- Cached baseline: the front bank passes all eight lane values. The worker inspects them individually and recomputes only if the value actually changed.
- Parallel prefilter: the front bank publishes relevant changed lanes. The same worker still performs its own cache check, but receives substantially fewer values.

The baseline already avoids expensive recomputation on unchanged inputs. This test therefore measures avoided downstream inspections and reduced backpressure; it does not obtain its gain by making the baseline recompute everything. Both modes must perform exactly the same useful kernel jobs and produce the same final results. There is extra parallel comparison/state hardware; this is not a claim of a free improvement, a general CPU/SIMD comparison or novel algorithm.

All data is synthetic and generated inside the FPGA. This is not a DDR/SRAM/disk/sensor bandwidth test. The two modes share the full implemented fabric, with the front bank's bypass flag selecting the path. It does not measure independently minimized area/power for two separate designs.

## Physical results

42 workloads passed:40 normal runs /20 matched pairs, plus2 deliberate result-corruption runs. Across the42 runs,791810560 logical scalar input values were generated and accepted on chip. Total timed cycles1861424563; every counter exactly matched the independently predicted count. Every normal run reported zero checker errors. Each deliberate fault reported exactly one bad cell with the expected actual/golden values. All run summaries were queried again and remained identical.

Each normal run's checker visits all256 final result cells. Across42 runs that is10752 cell checks, including deliberate fault cases. The host independently calculates final fingerprints, expected useful jobs, word inspections, forwarded batches/words and exact cycle counts. After fault tests, an additional clean sparse run passed and restored a zero-error result. That cleanup run is recorded separately and is not included in the42-workload totals.

For the same8388608 logical input values and an eight-round kernel:

| Pattern | Cached baseline cycles | Filtered cycles | Baseline / filtered |
| --- | ---: | ---: | ---: |
| Every value changes |85983234|85983234|1.000x|
| Approximately half change |52429826|44041474|1.190x|
| Approximately1/16 change |23070594|6293890|3.666x|
| Approximately1/1024 change |18941946|1051088|18.021x|
| Unchanged after initialization |18876418|1051088|17.959x|

In the approximately1/1024 case, downstream inspections drop from8388608 to8447, while BOTH paths perform8447 useful kernel computations and have identical final fingerprints. At the nominal50MHz oscillator, the measured cycles correspond to378.838920ms versus21.021760ms. The clock frequency has not been independently calibrated; cycle ratios do not depend on that conversion.

Longer cases:134217728 logical values at change shift10 took303040506 baseline cycles versus16779728 filtered cycles (18.059918x). Nominal times6.060810120s versus0.335594560s. Both performed131327 useful kernel jobs. The long unchanged case reduced downstream inspections from134217728 to256 (524288x fewer inspections), but pipeline time improved17.997427x. The front end still receives and compares every input; the inspection reduction is NOT a reduction in total system work/energy by524288x.

The dense long control processes33554432 values and takes343932930 cycles in either mode, demonstrating no throughput benefit when every value changes. Source-side processing bounds the sparse case near one eight-value batch per clock. GPIO was not exercised as a limiter.

Evidence: logs/hardware-onchip.log, artifacts/hardware-results.json, artifacts/paired-results.json, artifacts/cases.jsonl and logs/hardware-final-clean.log. Initial run logs omitted the seed field in their JSON lines, but the checker explicitly validated the decoded FPGA seed before printing. The saved per-case manifest records it; postprocessing reconciles every case/configuration and fingerprint. The final checker now includes seeds in printed results. No expected result is recorded without first asserting equality with the decoded device summary.

## Source, computation and independent checking

Source record index determines address=index mod32, visit=floor(index/32). For lane0..7:

    epoch = (visit + lane*13 + address*7) >> change_shift
    value = epoch XOR seed XOR ((lane+1)*9E3779B9 mod2^32)
                  XOR (address*01010101)

Lane/address offsets stagger changes instead of making every lane change at exactly the same boundary. Values are held stable when the comparison bank applies backpressure. Source batches cover every address once per sweep. Tests include minimum and maximum batch-count exponents5/24, change shifts0/1/4/10/24, kernel rounds1/8/16, several seeds and an initially zero-valued cell.

For each relevant cell update, the worker initializes h=value XOR cell_index XOR D1B54A35 and performs1..16 sequential rounds:

    h = rotate_left(h,5) + (h XOR A5A5A5A5) mod2^32

The worker keeps its own observed values and validity bits, so both modes skip expensive recomputation when unchanged. A selected word needs two control/inspection cycles; kernel rounds are additional real arithmetic cycles. A batch has capture/retirement overhead. This deliberately defined serial consumer is the baseline, not an instruction-accurate processor model.

After RUN drains, a separate checker derives the final expected input directly from the source formula, recomputes each cell and compares all256 stored results. It does not use the worker's observed-history cache as its oracle. It folds actual cells into an order-dependent32-bit fingerprint. Rust independently computes that fingerprint and all work counts. Mode bit1 deliberately flips bit0 of worker result cell0; the checker must report one error and correct diagnostics. Such runs are not treated as unexpected failures.

## Measurement boundary and timing model

The counter starts in RUN and stops only after the last accepted input, empty front output and idle worker. Source stalls and worker drain are INCLUDED. Configuration reception, reset/preparation, final checking and UART report/query transmission are EXCLUDED. This isolates the complete source/filter/worker pipeline from serial transport. Each normal run still uses an80-byte report and an80-byte query response afterward; these bytes are never part of the input stream or measured elapsed cycles.

For N batches, R kernel rounds, and J actual changed word updates (including initial publication), baseline cycles are:

    2 + 18*N + R*J

The filtered timing predictor uses relevant event positions and worker service time. A filtered batch with k changed lanes takes (2+R)*k+2 worker cycles. The recurrence includes the single-entry front output buffer and exact source backpressure. It was cross-checked against an independent cycle-by-cycle queue/worker scheduler on440 small configurations. Actual FPGA counters match for every measured large run. These models check a declared architecture; they are not an oracle for how a general-purpose CPU should perform.

## Validation and build history

-14 Rust unit tests pass; cargo fmt and strict all-target Clippy pass. No third-party host crates. Windows GNU Rust1.78 with self-contained rust-lld, release/native CPU optimization.
-11 UART-driven RTL simulation fixtures pass, checking exact cycles, work counts, complete final-map fingerprints, stable queries, invalid CRC rejection and deliberate checker-fault detection.
-The comparison bank uses a small timing optimization: capture output payload/address on every accepted input, and control semantic publication separately with out_valid. Payload while invalid is unspecified by the ready/valid interface. Valid results, latency and stalled stability are unchanged.
-The full actual8-lane/32-address/32-bit bank with that optimization passed fresh base cases, temporal induction and five reachability covers. Formal files/logs are in formal/. The autonomous controller, worker and checker are simulation/hardware validated, not formally proven as a complete system.
-First route failed50MHz (43.69MHz estimate), so it was never loaded. Critical path involved a comparison-controlled wide payload-register enable. Removing that long enable dependency produced a52.82MHz estimate, PASS at50MHz, without adding latency.
-The router can return success while reporting a timing failure. build.sh now explicitly reads routing.json and refuses assembly/deployment unless every reported target passes50MHz. Earlier failed timing logs are retained in logs/first-route-failed.*. Previous stream-v2 passing timing evidence is unaffected.
-All128 final route warnings are unused/no-connection output ports of truncated arithmetic/DSP structures. They were reviewed; there are no other warning classes. Six unselected CARRY4 DI pins are reported as don't-cares; no functional constant holdouts, local constant repairs, force or timing-failure overrides were used in the final route.
-Bitread parses the generated image; exact RTL/constraints and bitstream hashes were verified before volatile programming. Logs are saved. No configuration-flash programming was issued.

## Reproduce

The board needs its supplied DC adapter, JTAG for loading and UART for commands/results. Only clk50 G22, UART RX B20 and UART TX C22 are used, all LVCMOS33 as established from the pinned BaseC platform source. Exact board-revision schematic and measured oscillator frequency remain unavailable.

OpenXC7 binary packages/database and the cached Kintex routing database are the existing environment described in ../OPENXC7.md. From the local Linux directory /opt/mcpu-onchip-v3, bash build.sh builds and enforces timing. Source paths in build.sh are machine-local and documented, not an installed general-purpose package.

Use Vivado batch with program_onchip.tcl to load artifacts/mcpu_onchip.bit into volatile configuration. It targets only the known DigilentXXXXXXXXXXXX /xc7k325t_0. Startup flash remains untouched; power cycling restores its prior startup image.

The checked Windows executable is artifacts/mcpu-onchip-check.exe:

    mcpu-onchip-check.exe COM5 --onchip
    mcpu-onchip-check.exe COM5 --onchip-clean
    mcpu-onchip-check.exe COM5 --onchip-manifest cases.jsonl
    mcpu-onchip-check.exe COM5 --onchip-fixtures fixtures.txt

The first runs the42-workload suite; clean runs one zero-error sparse workload; manifest and fixtures are offline generation and do not open the port. The host sleeps outside the measurement window for the predicted duration before reading, avoiding a5-second COM timeout on long tests. Sleep is not used as the compute measurement. Every returned counter/configuration/fingerprint is checked, and every successful summary is queried again for stability.

The source crate in host/ preserves the earlier diagnostic functions too, so --onchip is required for this FPGA image. Compile with the existing GNU Rust linker as documented in ../stream-v2/host/verify.ps1; do not use the default older protocol against the new image. Run cargo fmt, test and strict Clippy when modifying the checker. Existing code distribution licensing remains undecided; board metadata provenance/tool licenses are unchanged from the prior experiments.

## Control protocol

Request15 bytes: A5 5A, version03, opcode(1 run/2 query), sequence, mode(bit0 bypass/bit1 inject result fault), log2(batch_count)5..24, change_shift0..24, kernel_rounds1..16, seed32-bit LE, CRC16-CCITT-FALSE LE. CRC covers bytes after magic through seed. Invalid CRC/ranges return an error without starting work. Query replays the last completed run, or returns no-result status. Commands during active computation/report transmission are not queued; wait for completion.

Report80 bytes: magic4D43/version03/sequence/status, mode, log, shift, rounds, reserved0, seed(10..13), cycles(14..21), accepted batches(22..29), inspected words(30..37), useful jobs(38..45), forwarded batches(46..53), forwarded words(54..61), fingerprint(62..65), error count(66..67), first actual(68..71), first expected(72..75), first cell(76), reserved0(77), CRC16(78..79). Integers LE; CRC covers bytes2..77. Status0 completed,1 CRC error,2 invalid command/timeout,3 no completed result. Mode2/3 faults intentionally produce one checker error within a completed run.

## Interpretation

This experiment DOES demonstrate fewer physical FPGA cycles for identical useful results in a particular locally fed sparse pipeline. It supports the central idea that parallel retained-state filtering can spare a downstream consumer redundant inspections. It does NOT establish a corresponding CPU/GPU speedup, optimized-processor superiority, energy savings, external memory/storage bandwidth, pin-count scaling, driver elimination, general SLAM correctness or a complete dynamic MCPU mesh. All inputs are generated internally and all retained state fits on chip. Larger real applications and direct external input interfaces remain separate experiments.
