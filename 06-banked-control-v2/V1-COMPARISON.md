# Matched FPGA-to-FPGA comparison

Five physical snapshot workloads have equivalent region contracts: all16 regions cover all65,536 cells, threshold/rule settings match, initial values are zero, and input values at every publication barrier follow the same global-address equations. For shift10, bank offsets are multiples of2048, so row-based and global-address low-bit selections coincide. Update order within a frame differs; additive summaries and barrier semantics make that order immaterial here. Other region maps and addressed workloads are deliberately excluded.

Both v1 and v2 repeated each case twice. Saved replies pass CRC; accepted/changed counts, logical publications, trace, and all512 bytes of region records match exactly across versions. On-chip independent checkers report zero errors. This compares compute cycles only, with initialization, verification and UART outside both intervals. It is not a CPU speedup or end-to-end timing result.

| Pattern | Shift | Frames | v1 cycles | v2 cycles | Cycle reduction |
| --- | --- | --- | --- | --- | --- |
| 1 | 10 | 8 | 2,097,288 | 49,544 | 42.332x |
| 1 | 0 | 4 | 1,048,644 | 24,772 | 42.332x |
| 0 | 0 | 4 | 1,048,644 | 24,772 | 42.332x |
| 3 | 0 | 4 | 1,048,644 | 24,772 | 42.332x |
| 2 | 0 | 4 | 1,048,644 | 24,772 | 42.332x |

The approximately42.33x improvement reflects32 parallel memory/update lanes and factoring additive statistics through bank summaries, versus v1's selected single-cell path. It supports a real architectural improvement over our own hardware baseline. The CPU comparison remains separate: the CPU also receives bank factorization, packed input and full-recomputation candidates, and is faster in23 of24 cases; the remaining nominal FPGA advantage is only about2.5%. This does not establish superiority to an optimized PC or novelty over existing hardware techniques.

Source evidence: logs/v1-reference-raw.jsonl, logs/physical-raw.jsonl, artifacts/results.json, artifacts/v1-v2-matched.json. Prior v1 bitstream SHA256 a5179361ab3c0033b35dc140abdc831cb0eeae7c19a9ceb69dfb1713b14c2d00; new bitstream f3beda85d6eaeda7932bbc7f61c9a97b05b3d8ddff79cd4e7dadc61c2b4df9ed. Original v1 source/image/evidence and verified backup remain preserved.
