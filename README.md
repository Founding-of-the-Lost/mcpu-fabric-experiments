# MCPU fabric experiments

On-chip experiments from the MCPU hobby project, run on a Kintex-7 board (XC7K325T "Base C") between 26 and 29 October 2026, before the PCIe work.

The idea behind MCPU: keep state next to the data, compare each new value with the old one, and pass on only what changed. These experiments built that up step by step. First came one comparison bank. Then came banked memory with dirty tracking. Last came a runtime-programmable fabric of 16 linked nodes that the CPU can rewire without rebuilding the FPGA.

Every result below was measured on the real board. Host programs talked to it over UART, and bitstreams were loaded over JTAG into volatile memory (flash was never written). Each reply was checked against an independent Rust model.

**Important caveat:** these are internal FPGA gains: fewer cycles on the chip, compared with the chip's own baseline. Whole-application CPU advantage and power savings were **not** demonstrated. Where an optimized CPU version was measured, the CPU usually won.

Related repositories:
- [mcpu-notes](https://github.com/Founding-of-the-Lost/mcpu-notes) - project hub, timeline and retrospective
- [k7-pcie-endpoint](https://github.com/Founding-of-the-Lost/k7-pcie-endpoint) - the later PCIe endpoint
- [mcpu-pcie-bringup-log](https://github.com/Founding-of-the-Lost/mcpu-pcie-bringup-log) - PCIe bring-up history
- [mcpu-change-filter](https://github.com/Founding-of-the-Lost/mcpu-change-filter) - the 1 GB DDR3 change-filter experiment that came after

## Experiments

| # | Folder | Goal | Key verified result | Caveat |
|---|---|---|---|---|
| 1 | [01-counter-v1](01-counter-v1) | First retained-state comparison bank (8 lanes) | Hardware counters exact; 1024x fewer logical updates on a synthetic pattern | Synthetic data, counters only |
| 2 | [02-stream-v2](02-stream-v2) | Send real data over UART, return only changes | 406 requests / 100,848 values exact; bank formally proven | UART slower than the CPU end to end |
| 3 | [03-onchip-v3](03-onchip-v3) | Take UART out of the measured path | 42 workloads pass; ~18x fewer worker cycles on sparse data | Synthetic; gain falls with density |
| 4 | [04-incremental-ml-v1](04-incremental-ml-v1) | Digit classifier that updates only from changed pixels | Exact on 16,230 inferences; 5.356x fewer cycles for single-pixel changes | 0.73-0.89x (slower) on dense or unrelated frames |
| 5 | [05-grid-control-v1](05-grid-control-v1) | Runtime-configured region statistics over a 256x256 grid | 1,478 records, zero checker errors | CPU faster in 24/24 cases |
| 6 | [06-banked-control-v2](06-banked-control-v2) | 32 parallel memory banks | 42.33x fewer compute cycles than v1 | CPU won 23/24; the one FPGA win was ~2.5% |
| 7 | [07-dirty-control-v3](07-dirty-control-v3) | Dirty bits: skip banks that did not change | Up to 1.49x faster than full rebuild; all normal runs exact | Fewer enables do not prove lower power |
| 7b | [07-dirty-control-v3/power](07-dirty-control-v3/power) | Power study | XADC voltages/temps and CPU package energy measured | No FPGA watts measured; no efficiency claim |
| 8 | [08-stream-control-v4](08-stream-control-v4) | Pipeline the bank engine | Up to 2.98x faster than v3; 44.6 M values exact | CPU faster in 24/24 (best 0.94x) |
| 9 | [09-node-fabric-v5](09-node-fabric-v5) | 16 runtime-programmable nodes, 32 banks, lossless queues | Six configurations on one image; 6,301 records, zero mismatches | No CPU or power comparison |
| 10 | [10-node-speed-v6](10-node-speed-v6) | Faster scheduling for the fabric | 1.5x (feedback) and 1.198x (sparse memory) over v5 | Optimized CPU faster in 19/19 cases |
| 11 | [11-node-prefetch-v7](11-node-prefetch-v7) | Prefetch the next memory row | 1.488x dense / 1.665x sparse over v6 | Internal FPGA gain only |
| 12 | [12-node-context-v8](12-node-context-v8) | Four interleaved contexts to hide feedback latency | 30,311 audited records; 3.25-4.0x vs same-image control; dense64 258 -> 68 cycles | Component kernels; setup/UART excluded |
| 13 | [13-notification-stream-v1](13-notification-stream-v1) | Compact 32-bit event word + FIFO | Passes dual-simulator tests and mutations | Simulation only, never on hardware |
| 14 | [14-gpu-reference-v1](14-gpu-reference-v1) | Same compare primitive on an RTX 3080 Ti | 21.2 M results match the CPU version | Exploratory timings; transfer cost dominates |

Each folder has a short `README.md`, the RTL, constraints, build scripts, host clients, example programs (`.mcpu`) and small results. `NOTES.md` (or `history/`) holds the original lab notes, written during the work. They are long and dense, and they refer to some files not included here (bitstreams, executables, backups). The `shared/` folder holds files that were identical across experiments.

## How to reproduce (general)

**Board:** Kintex-7 XC7K325T-2FFG676 "Base C" board with a 50 MHz oscillator, a CH340 USB-UART and a Digilent-compatible JTAG cable. Only three pins are used: clock G22, UART RX B20, UART TX C22.

**Toolchain (open source):**
- Yosys (from oss-cad-suite), nextpnr-xilinx and prjxray / prjxray-db (from openXC7). The project ran these in WSL2 Ubuntu. `build.sh` in each folder shows the exact flow: `synth_xilinx` -> `nextpnr-xilinx` at 50 MHz with a timing gate -> `fasm2frames` -> `xc7frames2bit`. Paths in the scripts (`/opt/...`, `/root/.apio/...`) are from the original machine; change them to suit yours.
- The prjxray database only has the -1 speed grade (`xc7k325tffg676-1`); the board is -2. Timing is therefore conservative.
- Icarus Verilog for simulation. Vivado (free edition) was used only for XSim and the JTAG hardware manager (`program_*.tcl`), not for synthesis. Edit the cable serial (`XXXXXXXXXXXX`) in `program_*.tcl`.

**Host clients:** Rust (`cargo build --release` in `host/`). Typical commands:
- `--fixtures FILE` or `--script-fixtures SCRIPT FILE` writes the simulation fixtures (the large ones are not stored here).
- `--run examples/NAME.mcpu COM5 raw.jsonl` runs an example on the board and checks every reply.
- `--hardware COM5 raw.jsonl` or `--bench-hardware COM5 raw.jsonl` runs the full campaign.

Python scripts in `tools/` summarize and audit results. Copy executables to a local disk before running; running them from a network share stalled.

Steps: run `bash shared/link-shared.sh`, simulate, build, load the bitstream with `program_*.tcl` (volatile), then run the host.

## What is not included

Bitstreams, netlists, routed outputs, Vivado logs and reports, executables, large generated fixtures (the host regenerates them), raw logs over 500 KB (cut to the first 60 lines as `*.excerpt.jsonl`), the UCI digits dataset, vendor files and third-party board files. The pin facts come from the LiteX-Boards `bochenjingxin_kintex7_basec.py` platform file.

## Honest conclusion

The mechanisms worked exactly as designed, every time, on real hardware. Change-only processing saves a lot of on-chip work **when changes are sparse** (18x, 5.4x, and the v5 to v8 fabric gains). It ties or loses when changes are dense.

Against a modern desktop CPU running a well-optimized version of the same job, the FPGA did not win. The CPU won 89 of the 90 matched cases in experiments 5, 6, 8 and 10. The one FPGA win was about 2.5%, which is near parity. Power was never measured on the FPGA side. The same ideas (dirty tracking, change-only inference, event-driven I/O) also exist elsewhere. What these experiments give is a working, tested, reproducible design, not a proven speedup for a whole PC.

## License

License: MIT, see `LICENSE`. Copyright (c) 2026 Founding-of-the-Lost. Third-party parts keep their own licenses: files adapted from LiteX/LitePCIe/LiteDRAM keep their BSD-2-Clause notices, and anything derived from the UCI handwritten-digits dataset stays under CC BY 4.0 with its attribution. No AMD/Xilinx files are included.
