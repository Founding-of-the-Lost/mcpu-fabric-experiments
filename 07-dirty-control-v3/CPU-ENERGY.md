# CPU package-energy telemetry

Two trials of each native single-thread workload were bracketed by five-second idle intervals. Each workload loop ran ten seconds. The package counter reported 4.18–5.60 W during load phases and 2.99–4.36 W during idle phases.

| Workload | Trial | Jobs | Package W | Bracketing idle W | Total package mJ/job |
| --- | --- | --- | --- | --- | --- |
| dense | 1 | 87,154 | 4.183 | 3.874 | 0.4872 |
| zero | 1 | 355,265 | 5.596 | 4.075 | 0.1578 |
| updates | 1 | 362,886 | 4.390 | 3.480 | 0.1212 |
| dense | 2 | 86,296 | 4.660 | 3.234 | 0.5412 |
| zero | 2 | 350,873 | 4.505 | 3.336 | 0.1286 |
| updates | 2 | 398,730 | 5.427 | 3.522 | 0.1363 |

Dense and zero jobs each contain four complete 65,536-value frames. Addressed-update jobs contain eight frames of32updates/bank,32banks. Dense uses full-bank recomputation and retained-memory copying; zero uses unchanged-chunk skipping; updates use packed shared-row inputs. Bank-factorized region summaries and publication/trace state are included. Correctness is checked before and after sustained loops. Process launch, trace preparation, validation and resets are included in the energy phase; job count covers completed workload traces. This differs from earlier compute-only timing boundaries.

The native counter descriptions explicitly identify energy as picowatt-hours, average power as milliwatts and meter time as milliseconds. Conversion:1pWh=3.6e-9J. A second calculation using the same provider's PowerCounter/1000 agreed with energy-delta watts within0.2%; this checks conversion consistency, not electrical calibration; that check ran with background routing active and is not an isolated workload measurement. Raw cumulative values, timestamps and conversion calculations are preserved.

The FPGA router was paused during the energy sequence and resumed afterward; other simulation/implementation jobs were idle. Ordinary OS/background activity, unlocked CPU frequency/affinity, hybrid-core scheduling and sensor/model accuracy remain uncontrolled. Two repeats do not establish statistical confidence. The changing idle baseline prevents precise attribution to the one benchmark thread. Baseline-subtracted numbers remain in the CSV/JSON as exploratory estimates, not a claimed per-thread energy measurement.

These are software-exposed Intel package-energy telemetry values, not calibrated electrical measurements or whole-PC wall power. RAPL core/package domains overlap; only PKG is used, never their sum or _Total. FPGA-board current is unavailable, so no FPGA/CPU energy-efficiency ratio is supported. The rejected unplaced/vectorless FPGA estimate must not be substituted for a board-power measurement.
