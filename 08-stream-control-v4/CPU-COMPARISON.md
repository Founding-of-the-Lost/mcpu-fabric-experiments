# Optimized CPU component comparison

Best of historical and fresh measured optimized CPU medians; nominal 50MHz FPGA compute only. CPU reset/input preparation/checker/transfers excluded; no affinity/frequency lock. Selecting the best candidate per case is an optimistic CPU envelope, not a measured adaptive policy. All candidates match the FPGA publication trace and emitted count, with frame-by-frame oracle validation outside CPU timing. CPU is one thread, warm RAM, 128 KiB retained state, eight trials of at least 50 ms each.

FPGA compute is below the selected CPU median in 0/24 cases. CPU/FPGA time reaches 0.9357x; the largest FPGA/CPU time is 6.834x. Near-parity results are not convincing acceleration evidence.

| Fan-out | Input beats | Pattern | FPGA compute us | CPU us | FPGA / CPU time |
| --- | --- | --- | --- | --- | --- |
| 1 | 1 | 1 | 8.320 | 2.156 | 3.860x |
| 1 | 32 | 1 | 23.200 | 19.029 | 1.219x |
| 1 | 0 | 1 | 335.840 | 63.626 | 5.278x |
| 1 | 0 | 1 | 167.920 | 109.212 | 1.538x |
| 1 | 0 | 0 | 166.000 | 109.186 | 1.520x |
| 1 | 0 | 3 | 165.360 | 24.196 | 6.834x |
| 1 | 32 | 4 | 11.600 | 9.981 | 1.162x |
| 1 | 0 | 2 | 167.920 | 110.764 | 1.516x |
| 4 | 1 | 1 | 8.320 | 2.771 | 3.003x |
| 4 | 32 | 1 | 23.200 | 19.841 | 1.169x |
| 4 | 0 | 1 | 335.840 | 62.689 | 5.357x |
| 4 | 0 | 1 | 167.920 | 109.207 | 1.538x |
| 4 | 0 | 0 | 166.000 | 109.497 | 1.516x |
| 4 | 0 | 3 | 165.360 | 24.464 | 6.759x |
| 4 | 32 | 4 | 11.600 | 10.386 | 1.117x |
| 4 | 0 | 2 | 167.920 | 109.798 | 1.529x |
| 16 | 1 | 1 | 8.320 | 3.764 | 2.211x |
| 16 | 32 | 1 | 23.200 | 21.240 | 1.092x |
| 16 | 0 | 1 | 335.840 | 63.694 | 5.273x |
| 16 | 0 | 1 | 167.920 | 110.181 | 1.524x |
| 16 | 0 | 0 | 166.000 | 110.263 | 1.505x |
| 16 | 0 | 3 | 165.360 | 25.090 | 6.591x |
| 16 | 32 | 4 | 11.600 | 10.854 | 1.069x |
| 16 | 0 | 2 | 167.920 | 109.961 | 1.527x |

The hardware also performs an independent full-memory verification scan; that scan, cold clearing and the fixed 640-byte UART reply are excluded from this component comparison. FPGA inputs are generated on chip; CPU inputs are prepared before timing. Neither is an external input-bandwidth measurement. CPU methods include chunk-skipping incremental updates, full-bank recomputation, dense membership reduction, and shared-row packed updates. Prior revisions and candidate sources remain preserved. No general CPU or energy advantage follows.
