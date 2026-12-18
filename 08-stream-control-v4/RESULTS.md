# Stream-control v4 physical results

V4 improves the same retained-state architecture: ordered snapshot reads, old-value/candidate capture, updates and writeback now overlap. Independent full-memory verification also reads one row per clock. Dirty-bank dependencies, runtime mappings/rules, selective lanes and actual RAM/register enables remain active. All 65,536 retained words are still verified every frame. Clock remains nominal 50 MHz.

## Evidence

- Physical: 802 recorded commands, 148 autonomous RUNs, 1,114 frames and 44,633,092 accepted values. All 147 normal runs matched the independent raw-memory Rust oracle byte for byte; the one deliberately corrupted summary was detected. Ten rejected commands preserved exposed state.
- Eighteen same-image fast/legacy schedule pairs matched all useful outputs, including region records, trace, events, accepted/changed counts and publications. Fill/drain lengths 1/2/3/17/2047/2048, alternating/high-only/all bank masks, dense/extreme/static patterns and raw tail/next-row reads were covered.
- Eighty-seven unique normal cases matched v3 exactly for all 512 region bytes, events, trace, accepted/changed counts and publication counts. Earlier source and all 107 v3 files remain hash-identical to the verified backup.
- Both XSim and Icarus: 744 fixtures / 743 engine commands pass. Both additionally asserted independently counted elapsed clocks against the engine formula on every RUN. The bad-CRC fixture belongs to the transport test. UART simulation: 14 transactions. Standalone memory simulation: 131,072 patterned writes and 131,072 raw read checks across all 32 banks. Seven Rust tests, formatting and strict Clippy pass.
- Routing estimate: 52.41 MHz against the 50 MHz constraint, conservative -1 database for the physical -2 device. All 6,305 routing warnings classify as unused primitive outputs. Explicit timing gate, assembly and bitstream readback pass. Volatile JTAG startup HIGH; no flash writes. Final hardware query reports clean zero state/errors.

## Measured clock improvements

| Matched comparison | Largest ratio | Meaning |
| --- | --- | --- |
| v3 / v4 compute | 2.98065x | Same inputs, retained-state results and publication semantics |
| v3 / v4 compute plus full checker | 2.49186x | Full independent memory scan enabled in both |
| v3 / v4 complete engine | 2.47431x | Includes clearing, command/control clocks and checker; maximum in a 128-frame run |
| Same-image legacy / fast compute | 2.97969x | Eighteen new boundary/control pairs |
| Same-image legacy / fast complete engine | 2.27896x | Three-frame controls include the fixed cold clear |

These maxima can occur in different cases. Complete-engine cycles are 2050 + frames + compute + verification. The testbenches count elapsed clocks independently; physical replies supply the checked compute/verification counters. Physical complete-engine time is derived from those verified schedules at an uncalibrated nominal clock, not an independent oscilloscope measurement. See CSV/JSON files for every case.

Fast snapshot compute/frame = beats + 2 + 17 + reduced banks. Slow snapshot/addressed compute/frame = 3*beats + 17 + reduced banks. Full checker/frame = 2050 fast or 4098 legacy. Gated compute read-enable count equals accepted values; ungated count equals 32*compute clocks. Counters exclude UART. The fixed 640-byte response alone needs about 55.6 ms at 115200 baud; it hides most of these gains in request wall time. UART is a debug/control path, not the measured input workload.

![Revision improvement](artifacts/revision-speedup.svg)

## Cost and CPU comparison

| Mapped primitive | v3 | v4 |
| --- | --- | --- |
| Registers | 15,730 | 16,285 |
| LUT primitives | 20,009 | 20,322 |
| CARRY4 | 2,097 | 2,121 |
| DSP48E1 | 101 | 101 |
| RAMB36E1 | 32 | 32 |
| BUFG | 1 | 1 |

Register cost rises 3.53% and LUT primitive count 1.56%. All 32 RAM read-enable ports retain their dynamic per-bank controls. These are mapped-netlist counts, not post-placement slice occupancy or measured power.

The best measured optimized CPU envelope still wins all 24 matched component cases. FPGA/CPU time ranges from 1.069x to 6.834x; dense snapshots are about 1.52x slower than the CPU. Forty-eight fresh candidate records were measured after synthesis/simulation finished and combined with 87 preserved historical records. The fastest median per case is an optimistic CPU envelope, not an adaptive implementation. See [CPU comparison](CPU-COMPARISON.md) for boundaries and per-case numbers. This result supports a substantial implementation improvement, not general desktop CPU superiority.

![CPU components](artifacts/cpu-components.svg)

## Limits and interpretation

This is a bounded additive bank/region controller over 128 KiB retained state, not a general processor or arbitrary neural mesh. Ordered snapshot rows permit safe overlap; arbitrary/repeated addresses retain the slower path. Inputs are generated inside the FPGA on a common row schedule. No external DDR, PCIe, asynchronous-source crossbar or driver replacement is implemented. This is hardware testing of synthetic autonomous workloads, not a real application or external-bandwidth demonstration. Finite test evidence is not an exhaustive formal proof.

No new FPGA watts or joules were measured. The previous CPU package-energy study and its limitations remain in v3; its 4.18–5.60 W package telemetry is not a v4 board measurement. Register/enable counts, temperature and voltage cannot establish energy efficiency. The prior default vectorless FPGA power estimate remains rejected. New pipelining can increase instantaneous switching; energy improvement requires actual current/power instrumentation.

Original Rust/Verilog; distribution licensing remains undecided. Toolchain revisions and constraints match the preserved v3 build (Yosys 0.63+173 rev66306a8ca, nextpnr/openXC7 rev0eae9fb, prjxray database a8fd3f462b6af16775babe5f938d257fc7e2a097). Vivado 2025.2 supplies XSim and JTAG; commercial synthesis/implementation license is unavailable. Open-tool timing is not full vendor signoff.

Final bitstream SHA256: `779b3397858ae5b066e801888bfe3b33281496015408f91b7061e3d2e9f43259`. Source/netlist/FASM bindings are in artifacts/BUILD-SHA256SUMS; complete evidence inventory in artifacts/FILE-SHA256SUMS.txt. Raw packets are in logs/physical-raw.jsonl; workers in tools/ reproduce CRC/counter, revision and CPU comparisons without live-device access.