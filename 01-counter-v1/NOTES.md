# Current on-chip benchmark

[onchip-v3/README.md](onchip-v3/README.md) records autonomous FPGA testing with UART excluded from the workload path.42 workloads pass; sparse cases take about18x fewer cycles than the same cached serial worker without front filtering. This is a synthetic on-chip result, not CPU/energy/storage performance. The FPGA currently runs onchip-v3 with a clean passing result. Earlier experiments follow for provenance.

# Latest: full-data hardware validation

See [stream-v2/README.md](stream-v2/README.md):406 real FPGA requests/100848 input values passed exact reference checks. Actual changed values are returned. Sparse filtering reduces65536 inputs to263 outputs; UART is slower end-to-end than the CPU reference. The FPGA currently runs stream-v2. Earlier counter-only demonstration follows for provenance.

# MCPU FPGA experiment

Status: PROGRAMMED AND HARDWARE COUNTER TESTS PASSED on 2026-10-26. UART variant loaded into volatile FPGA configuration; startup flash unchanged. COM5 hardware replies match expected bypass/filter/zero-mask results (524288/512/256 forwarded values from524288 inputs). See artifacts/hardware-results.json and OPENXC7.md. The1024x result is physical synthetic logical-update reduction, not CPU speedup or energy savings. Original VIO variant below still requires a Vivado synthesis license.

## Scope
Original RTL proof of retained-state filtering, not the complete configurable mesh framework. Eight parallel 32-bit lanes, each with 32 retained locations (256 values / 1 KiB), common location address, masked comparison against the immediately previous accepted input. First observations always forward, including with a zero mask. State updates on every accepted observation, including suppressed observations. Bypass forwards everything. Output preserves the full batch and a lane-valid bitmap; it is not a packed/compressed byte stream. Consumers must inspect the bitmap. No events are dropped under backpressure: valid input must remain stable until ready, and output remains stable until accepted. Reset intentionally discards pending events and invalidates retained state.

The board wrapper generates correlated synthetic streams, cycles over 32 addresses, and changes values every 2^shift visits. This is intentionally a simple reproducible source, not evidence of independent physical memory bandwidth or general application performance. Each run automatically stops after 65,536 active clock cycles, drains its output, and retains counters. The intended 50 MHz clock and eight lanes imply a target input capacity, not a measured achieved rate. Output payload is not transferred to a host in this prototype; only counters are exposed via VIO/JTAG. No CPU speedup claim can be made from those counters.

## Files
- mcpu_bank.v: reusable comparison bank with ready/valid output.
- mcpu_top.v: finite synthetic run and VIO controls/counters.
- board.xdc: only external signal is the 50 MHz input, G22/LVCMOS33. No GPIO outputs driven.
- build.tcl: generates AMD VIO, synthesizes/implements, emits timing/utilization/DRC reports, debug probes and bitstream only after successful implementation and nonnegative setup slack.
- tb.v / simulate.tcl: deterministic software-style scoreboard with stalls, bubbles, repeated values, mask changes, reset and bypass.
- tb_top.v / simulate_top.tcl: VIO simulation stub and exact full-run counter assertions. Stub is simulation only; hardware build uses AMD IP.
- logs/: actual simulation and failed synthesis logs.

## Reproduce
Use a LOCAL working folder for Vivado, not the UNC share. Copy these source files there. Run from that folder using the installed Vivado executable:

    vivado.bat -mode batch -source simulate.tcl
    vivado.bat -mode batch -source simulate_top.tcl
    vivado.bat -mode batch -source build.tcl

Check simulation logs for PASS and absence of Fatal/Error; a simulator failure may not propagate as a nonzero outer Vivado exit status. Build requires a legitimate license covering this part. Hardware Manager detection does not require the same synthesis entitlement.

## Expected simulation results
For 65,536 batches (524,288 scalar values), shift=10:
- bypass: 524,288 forwarded values.
- mask=FFFFFFFF, filtering: 512 forwarded values, including initial state publication. Logical update reduction 1024x.
- mask=00000000, filtering: 256 forwarded values (initial observations only).

These are simulated synthetic event counts, NOT hardware/CPU/energy/storage results. First-publication cost and source correlation are included. No external SRAM, DDR3, PCIe, or UART performance tested.

## Hardware operation after successful licensed build and review
Load mcpu.bit and its matching mcpu.ltx into volatile FPGA configuration through JTAG; do not write configuration flash. Loading replaces the running design. No programming command has been executed by this task.
VIO outputs: enable (probe_out0), bypass (1), clear (2, initial 1), shift (3, five bits), mask (4, 32 bits, initial FFFFFFFF).
VIO inputs: cycles (probe_in0), accepted scalar values (1), forwarded scalar values (2), complete address sweeps (3), last forwarded lane bitmap (4).
Hold clear=1 and enable=0 while configuring; set shift=10 and chosen bypass/mask; release clear, then enable. Wait for cycles=65536 and stable counters. Disable and clear before changing rules and beginning another run. Mid-run reconfiguration is intentionally not a supported contract yet. VIO is a debug interface, not a production CPU control protocol.

## Provenance and licensing
Board source: https://github.com/litex-hub/litex-boards/blob/24ea22e7e89bc8bdb34e4ba98288f48fdfe09d44/litex_boards/platforms/bochenjingxin_kintex7_basec.py
upstream-basec.py and UPSTREAM-LICENSE preserve BSD-2-Clause notices, including Yuji Yamada's 2025 copyright. board.xdc uses its clock pin/configuration facts. Only that pin is used; the exact 20241210-REVC schematic has NOT independently been obtained. Manufacturer identifies Kintex7-BaseC, XC7K325T-2FFG676I, 50 MHz and 9-12 V input:
https://bochenjingxin.com/enterprise/products/92fbf1de-fae9-4707-abc7-4e628b02ae84
JTAG independently detected xc7k325t_0 through Digilent cable XXXXXXXXXXXX. JTAG ID does not independently confirm package or speed grade.

Original project RTL/Tcl licensing remains undecided under workspace instructions; this experiment does not relicense the rest of SlicedWhale. AMD-generated IP remains subject to AMD terms. No vendor-provided license files were downloaded or used.

## Remaining readiness gates
1. Resolve legitimate XC7K325T synthesis entitlement, or develop an alternative open-source build without VIO.
2. Complete synthesis and implementation; examine all timing checks, unconstrained paths, DRC, resource utilization, and debug clock operation.
3. Review package/clock provenance against the physical board; no claim of exact revision schematic verification.
4. Only then load volatile configuration and compare observed counters with expected results.
5. Add actual host data transfer and an efficient CPU reference before evaluating CPU work; measure whole-system energy separately.

OpenXC7 is an alternative supporting Kintex-7, but is not installed here. Its published installer targets Linux; WSL is absent. It is not a drop-in build for this VIO-based wrapper: a UART or supported JTAG transport must replace the AMD debug IP and be tested. No Windows feature installation, purchase, account registration or FPGA programming has been attempted.
https://github.com/openXC7/toolchain-installer
https://docs.amd.com/r/2025.2-English/ug973-vivado-release-notes-install-license/Supported-Devices

### WSL setup update (2026-10-26)
User authorized WSL installation. Windows features enabled successfully; WSL3.0.3 installed. Installer explicitly requires a Windows restart. Ubuntu and OpenXC7 are not yet configured/verified. No automatic reboot issued. See logs/wsl-install.log. After restart, finish Linux setup and adapt the VIO transport before attempting the open-source build.




