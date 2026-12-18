# Bank-parallel v2 physical results

Nominal FPGA compute time was below the selected CPU median in 1 of 24 matched component cases against the faster measured CPU method for each case. CPU/FPGA time ranged from 0.052x to 1.025x; above 1 favors the FPGA. Selecting the best CPU method per case is an optimistic CPU envelope, not a measured adaptive selection policy.

## Correctness evidence

612 recorded requests, 56 autonomous runs, 782 frames and 43,329,216 observations. All 55 normal runs matched the raw-memory Rust oracle; one injected bank-summary fault was detected. The host checked every reply byte including region statistics, thresholds, events and counters. Offline decoding independently checked CRC, metadata, timing equations and matched repeats. 8 rejected commands preserved exposed state. Two RTL simulators passed 553 engine transactions from 554 fixtures; the CRC-corrupt fixture is checked in the UART/physical suites. UART simulation passed 14 transactions. All 65,536 retained words were directly read in two standalone RAM patterns (131,072 patterned writes and 131,072 raw read checks, plus initial clear). Physical direct reads cover all bank boundaries and random locations; walking-bit writes/readback cover all 32 banks. Finite evidence, not an exhaustive hardware proof.

## Matched timing results

| Fan-out | Input | Pattern / shift | FPGA us | CPU us | CPU method | CPU / FPGA time |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 1 updates/bank | 1 / 0 | 8.320 | 2.256 | incremental_dense_mask_packed | 0.271x |
| 1 | 32 updates/bank | 1 / 0 | 23.200 | 20.092 | incremental_dense_mask | 0.866x |
| 1 | snapshot | 1 / 10 | 990.880 | 65.371 | incremental_dense_mask | 0.066x |
| 1 | snapshot | 1 / 0 | 495.440 | 116.020 | full_snapshot_dense_mask | 0.234x |
| 1 | snapshot | 0 / 0 | 495.440 | 118.735 | full_snapshot_dense_mask | 0.240x |
| 1 | snapshot | 3 / 0 | 495.440 | 26.091 | incremental_dense_mask | 0.053x |
| 1 | 32 updates/bank | 4 / 0 | 11.600 | 10.805 | incremental_dense_mask | 0.931x |
| 1 | snapshot | 2 / 0 | 495.440 | 118.342 | full_snapshot_dense_mask | 0.239x |
| 4 | 1 updates/bank | 1 / 0 | 8.320 | 2.923 | incremental_dense_mask_packed | 0.351x |
| 4 | 32 updates/bank | 1 / 0 | 23.200 | 21.821 | incremental_dense_mask | 0.941x |
| 4 | snapshot | 1 / 10 | 990.880 | 66.906 | incremental_dense_mask | 0.068x |
| 4 | snapshot | 1 / 0 | 495.440 | 121.465 | full_snapshot | 0.245x |
| 4 | snapshot | 0 / 0 | 495.440 | 119.788 | full_snapshot_dense_mask | 0.242x |
| 4 | snapshot | 3 / 0 | 495.440 | 25.517 | incremental_dense_mask | 0.052x |
| 4 | 32 updates/bank | 4 / 0 | 11.600 | 11.328 | incremental_dense_mask | 0.977x |
| 4 | snapshot | 2 / 0 | 495.440 | 118.783 | full_snapshot_dense_mask | 0.240x |
| 16 | 1 updates/bank | 1 / 0 | 8.320 | 3.906 | incremental_dense_mask_packed | 0.469x |
| 16 | 32 updates/bank | 1 / 0 | 23.200 | 22.926 | incremental_dense_mask | 0.988x |
| 16 | snapshot | 1 / 10 | 990.880 | 67.384 | incremental_dense_mask | 0.068x |
| 16 | snapshot | 1 / 0 | 495.440 | 120.521 | full_snapshot | 0.243x |
| 16 | snapshot | 0 / 0 | 495.440 | 118.939 | full_snapshot_dense_mask | 0.240x |
| 16 | snapshot | 3 / 0 | 495.440 | 25.981 | incremental_dense_mask | 0.052x |
| 16 | 32 updates/bank | 4 / 0 | 11.600 | 11.886 | incremental_dense_mask | 1.025x |
| 16 | snapshot | 2 / 0 | 495.440 | 120.490 | full_snapshot_dense_mask | 0.243x |

## Meaning and limits

The redesign physically uses 32 independent banks/compare-update lanes and a three-clock input beat, then factors additive region statistics through bank summaries. Runtime configuration works without a new bitstream. The region vocabulary changed to unions of complete banks; this is not a drop-in replacement for v1's finer tile maps. No arbitrary processor, timer/GPIO, DDR or PCIe interface is implemented.

Hardware timing includes source generation, memory reads/writes, comparison, summary updates, reduction and publication. Initialization, checker and UART are excluded and must be included for deployment latency. CPU timings include retained data updates, bank/region summaries, publication and trace folding; reset, allocation, input construction and correctness checks are excluded. Snapshot CPU candidates include unchanged-chunk incremental processing and full-bank recomputation with retained-memory copying. Each was measured with sparse-bit region reduction and with an additional dense-membership fast path; addressed inputs also have a packed shared-row candidate; all87 candidate records are retained. Both have frame-by-frame raw-memory/aggregate checks outside timing. Eight trials/candidate, >=50 ms each; no frequency or affinity locking. Warm-RAM input, 128 KiB retained state, one CPU thread. No beyond-cache, end-to-end throughput, energy or real sensor workload claim. Bank-specific input values are generated internally on one shared row schedule, not delivered through measured external hardware. This is not a full crossbar or32independent asynchronous request queues. A nominal schedule-derived input ceiling is not an external-bandwidth measurement.

Route timing is an open-tool estimate at nominal 50 MHz, not independent oscillator calibration or full vendor timing signoff. The fixed 640-byte debug reply always sends all region records; logical event suppression is not packed wire traffic reduction. Statistical summaries and fingerprints are not collision-free identities. Original work and v1 backup remain preserved.


The largest nominal advantage is only1.02462x (about2.5% in this campaign); with unlocked CPU frequency/scheduling and an uncalibrated FPGA clock, this is near parity, not convincing acceleration evidence. See [V1-COMPARISON.md](V1-COMPARISON.md) for the separate42.33x compute-cycle improvement over five equivalent workloads on our prior FPGA design.
