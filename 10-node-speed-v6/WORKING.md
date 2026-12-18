# Completed v6 checkpoint

Implementation, final timing gate, simulation, physical programming, application tests, CPU comparisons and evidence analysis are complete. See RESULTS.md for measurements and limits. Canonical source: this directory. Windows stage: C:\Users\user\AppData\Local\Temp\mcpu-speed-v6. Final Linux build: /opt/mcpu-speed-v6-final. The initial /opt/mcpu-speed-v6 and preserved /opt/mcpu-speed-v6-failed47 are NOT the final image.

Current FPGA: v6, volatile JTAG only; startup HIGH confirmed, final reset/query all state bytes zero. Flash untouched. Bit SHA256 636bb7abc4fd6c27bae2a5730faac54d854b3a4a072867726cba1fc8f8c0a99e.

Final routed 53.61 MHz meets 50 MHz. The first 47.51 MHz candidate was rejected and never programmed. Registered execute flags removed the comparison-to-control critical path while retaining the measured cycle savings. Failed candidate archived in artifacts/failed-47mhz.tar.gz.

Icarus and XSim passed primary1599, legacy1599, benchmark6028, safety113; independent elapsed-clock assertions passed. UART33, full RAM, stress263, routing4042 and resume316 passed. Six deliberate unsafe mutants detected. Rust14 tests, fmt and strict Clippy passed.

Physical v5 baseline3049 packets; v6 recorded14114 packet pairs; 19 cases/57 measured mode pairs; 16 exact lossless feedback frames; 100 exact standalone client frames. CPU41 candidate measurements include specialized and memoized alternatives; best CPU won all19. All result verification passed. No new watts, PCIe bandwidth, external-memory throughput or system-speed claims.

Original v5 preserved in place and backed up under ../backups/before-speed-v6-20261027-133448/node-fabric-v5 (149 files). No behavior changes remain pending. Future work on concurrent ingestion requires explicit cache invalidation, and end-to-end utility requires a real application measurement.
