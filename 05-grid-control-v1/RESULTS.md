# Grid-control v1 results

The CPU was faster in 24 of 24 matched component cases. The nominal FPGA/CPU time ratio ranged from 4.305x to 859.385x. Values above 1 mean the FPGA took longer.

## Physical correctness

1478 raw command/reply records passed independent CRC/metadata decoding. 108 accepted autonomous runs covered 547 frames and 19,565,622 logical observations. Normal runs had zero checker errors; one deliberately corrupted aggregate was detected. Runtime Rust compared every defined snapshot field except the separately measured configuration-cycle counter, including every committed region sum, squared sum, nonzero/member count, threshold, events and compute/verification counters.

| Fan-out | Input | Frames | Updates | Pattern / shift | FPGA cycles | CPU median ns | FPGA / CPU time |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | updates | 8 | 16 | 1 / 0 | 648 | 948.0 | 13.671x |
| 1 | updates | 8 | 1024 | 1 / 0 | 32,904 | 27,593.4 | 23.849x |
| 1 | snapshot | 8 | 0 | 1 / 10 | 2,097,288 | 67,461.1 | 621.777x |
| 1 | snapshot | 4 | 0 | 1 / 0 | 1,048,644 | 941,105.6 | 22.285x |
| 1 | snapshot | 4 | 0 | 0 / 0 | 1,048,644 | 266,964.9 | 78.560x |
| 1 | snapshot | 4 | 0 | 3 / 0 | 1,048,644 | 24,404.5 | 859.385x |
| 1 | updates | 4 | 32 | 4 / 0 | 580 | 740.1 | 15.673x |
| 1 | snapshot | 4 | 0 | 2 / 0 | 1,048,644 | 964,201.0 | 21.752x |
| 4 | updates | 8 | 16 | 1 / 0 | 648 | 1,348.5 | 9.611x |
| 4 | updates | 8 | 1024 | 1 / 0 | 32,904 | 49,601.5 | 13.267x |
| 4 | snapshot | 8 | 0 | 1 / 10 | 2,097,288 | 62,923.3 | 666.617x |
| 4 | snapshot | 4 | 0 | 1 / 0 | 1,048,644 | 1,719,037.6 | 12.200x |
| 4 | snapshot | 4 | 0 | 0 / 0 | 1,048,644 | 452,180.6 | 46.382x |
| 4 | snapshot | 4 | 0 | 3 / 0 | 1,048,644 | 25,105.2 | 835.399x |
| 4 | updates | 4 | 32 | 4 / 0 | 580 | 1,032.8 | 11.232x |
| 4 | snapshot | 4 | 0 | 2 / 0 | 1,048,644 | 1,695,313.3 | 12.371x |
| 16 | updates | 8 | 16 | 1 / 0 | 648 | 3,010.3 | 4.305x |
| 16 | updates | 8 | 1024 | 1 / 0 | 32,904 | 138,627.5 | 4.747x |
| 16 | snapshot | 8 | 0 | 1 / 10 | 2,097,288 | 75,617.9 | 554.706x |
| 16 | snapshot | 4 | 0 | 1 / 0 | 1,048,644 | 4,819,268.2 | 4.352x |
| 16 | snapshot | 4 | 0 | 0 / 0 | 1,048,644 | 1,183,316.3 | 17.724x |
| 16 | snapshot | 4 | 0 | 3 / 0 | 1,048,644 | 26,074.2 | 804.353x |
| 16 | updates | 4 | 32 | 4 / 0 | 580 | 2,663.5 | 4.355x |
| 16 | snapshot | 4 | 0 | 2 / 0 | 1,048,644 | 4,727,718.2 | 4.436x |

## Interpretation

This is a working bounded programmable memory/control layer: retained128KiB grid,16overlapping regions, runtime tile maps/rules, ordered writes and publication barriers. It does not demonstrate speed superiority to the measured PC. Internal comparisons with cached full recomputation are controls, not the main CPU competitor. The CPU baseline already maintains incremental state and skips unchanged16-cell chunks; it avoids much of the same redundant work.

The FPGA currently spends four clocks per input plus17 per publication and uses a50MHz nominal clock. Complete snapshots still require65,536observations/frame. On-chip parallel region updates therefore do not automatically exceed CPU cache and instruction throughput. A streaming/pipelined or wider architecture would be a different implementation and requires fresh tests.

CPU trace construction, allocation, reset and correctness checks are outside CPU timing. Hardware initialization, verification and UART are outside hardware compute cycles; configuration and verifier costs are reported separately. Times are separate component measurements, not end-to-end deployment results. No clock calibration, CPU frequency/affinity locking, power, external DDR, PCIe or GPIO scalability measurement. The32-bit diagnostic fingerprints can collide and do not replace direct state comparisons.
