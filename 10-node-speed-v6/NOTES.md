# Node-speed v6: programmed and verified

The Kintex-7 implementation now executes changing counter/feedback networks **1.5x faster** than v5 and the 2,048-row sparse-memory workload **1.198x faster**. The lossless feedback test produces all 16 identical frames in 64 clocks instead of 96. No PCIe connection was needed.

The best measured optimized CPU implementation remains faster in all 19 benchmark cases. Quiet-state batching is a separate shortcut, not evidence of fresh-data throughput or desktop CPU superiority. Power and end-to-end application improvements are unmeasured.

See [measured results and limitations](RESULTS.md), [machine-readable results](artifacts/results.json), [per-case measurements](artifacts/comparisons.csv), and [wire contract](PROTOCOL.md). Sources, fixtures, simulation logs, physical packet logs, binaries, timing reports and the failed timing candidate are retained here.

The same image supports 16 programmable nodes, 32 retained-memory banks (128 KiB), atomic configuration, one-logical-tick feedback, and lossless queued output. Source reuse, registered no-work completion and guarded quiet batching reduce real elapsed clocks. RUN bit 4 selects the original six-clock schedule for controls.

The FPGA is loaded with `artifacts/mcpu_banked.bit` using volatile JTAG; flash was not written. The final cleanup reset left an empty queue and cleared state. SHA256: `636bb7abc4fd6c27bae2a5730faac54d854b3a4a072867726cba1fc8f8c0a99e`. Routed estimate 53.61 MHz meets the nominal 50 MHz clock. Three reviewed pins only: clock G22, UART RX B20, TX C22.

Host executable: `artifacts/mcpu-node-fabric.exe`. Copy executables to a local Windows directory before running; UNC execution stalled during baseline collection. Example command: `mcpu-node-fabric.exe --run PATH\examples\feedback-lossless-fast.mcpu COM5 LOCAL-RAW.jsonl`. This resets/configures the currently loaded image and runs the named test. `--bench-hardware COM5 LOCAL-RAW.jsonl` runs the complete matched benchmark; `--cpu-bench LOCAL-CPU.jsonl` benchmarks the host. UART is control/report transport, excluded from kernel timing.

`build.sh` documents the open-source synthesis/routing/assembly flow. `tools/verify_build.py` checks source-bound preprogram evidence; `tools/summarize_results.py` revalidates saved physical/CPU results. Build dependencies are external and not vendored. Vivado is used for XSim and JTAG, not licensed synthesis. The original 149-file v5 project is preserved and hash-verified against `../backups/before-speed-v6-20261027-133448/node-fabric-v5`.

Concurrent external writers, wall-clock event scheduling, DDR, PCIe and peripheral adapters are not implemented by this image. Quiet batching requires serialized immutable inputs and explicit invalidation on writes/configuration/reset. These constraints matter when extending the framework.
