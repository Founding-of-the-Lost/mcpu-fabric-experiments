# OpenXC7 UART variant

This is the current license-independent prototype. The older VIO/Vivado build remains as a separate variant. No FPGA load has been performed.

## Build environment
WSL2 Ubuntu26.04.1, Apio1.6.0 in /opt/mcpu-tools; managed binary packages in /root/.apio/packages. Packages: openxc7 2026.09.24, oss-cad-suite2026.09.15. Invoke one Apio setup command at a time: commands can automatically install packages. A concurrent automatic setup initially corrupted a package; sequential forced reinstall resolved it.
Apio's binaries support Kintex but its packaged databases/metadata omit Kintex. Additional data: openXC7/prjxray-db a8fd3f462b6af16775babe5f938d257fc7e2a097; openXC7/nextpnr-xilinx-meta 0acd2cf0361009c24efee6af9851a92ae9afc0e7. Both CC0, used as build tools/data rather than linked into the application. Preserve these revisions for reproduction. Project RTL is original, distribution licensing remains undecided.

Build sources: mcpu_bank.v, mcpu_uart.v, mcpu_uart_top.v, openxc7.xdc. Copy them and build_openxc7.sh into a LOCAL Linux folder; run bash build_openxc7.sh. Environment variables in the script permit alternate tool/data locations. One-time routing database generation requires roughly10GB RAM and1.3GB intermediate text; generated binary is roughly441MB. Actual build folder is /opt/mcpu-build. No upload/program command is in this script.

The available device database is xc7k325tffg676-1; vendor specifies physical -2. Target is conservatively50MHz, not the device's advertised maximum. Open-source timing analysis is not a substitute for vendor signoff or measured physical behavior. Source pin definitions are from the pinned LiteX BaseC platform; exact 20241210-REVC schematic remains unavailable. Only clk50 G22 input, UART RX B20 input, UART TX C22 output are used, all LVCMOS33.

## Operation
After separately loading a validated mcpu_uart.bit into volatile FPGA configuration, connect UART to the computer (retain JTAG and supplied DC power). run_uart.ps1 opens a specified COM port at115200baud/8N1 and runs bypass, filtered and zero-mask cases. It validates every returned result; it does not program the device.

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\run_uart.ps1 -Port COM5

Replace COM5 with the actual CH340 port. The per-process execution-policy flag is only for this local script, not a system policy change. Offline parser verification:

    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\run_uart.ps1 -SelfTest

The Windows harness is a hardware diagnostic script, not the final Rust host/core API. No serial access or physical result is implied by its offline self-test.

## Commands and packet
Commands are single binary bytes. Configuration accepted only while idle and not sending results. Reset retained state before each run. UART takes roughly87us per byte; host uses2ms command spacing. No ACK, retransmission or general-purpose stream transport is implemented yet.

| Byte | Meaning |
| --- | --- |
| 00 | Clear retained-state validity and counters, preserve configuration |
| 01 | Start run only when counters are zero |
| 02 / 03 | Disable / enable bypass |
| 20 / 21 / 22 | Comparison mask FFFFFFFF / 000000FF / 00000000 |
| 80..9F | Change-rate shift0..31 |

Each run is65536 clocks and524288 logical lane values. Results are sent once, after draining the comparison pipeline. Packet has32 payload bytes plus an XOR checksum of those32 bytes. All integer fields little endian:

| Offset | Bytes | Field |
| --- | --- | --- |
| 0 | 2 | ASCII MC |
| 2 | 1 | Protocol version1 |
| 3 | 1 | Bypass bit0; other bits zero |
| 4 | 8 | Active cycles |
| 12 | 8 | Accepted scalar values |
| 20 | 8 | Forwarded scalar values |
| 28 | 1 | Change-rate shift |
| 29 | 1 | Last forwarded lane bitmap |
| 30 | 2 | Reserved zero |
| 32 | 1 | XOR checksum |

At shift10: bypass524288 forwarded; filter512; zero-mask256. Filter count includes first observation of all256 locations. These are synthetic logical-event counts, not packed transfer-byte counts, actual CPU work, energy, physical printing or external-memory throughput. The generator is correlated across lanes. Only counts leave this demonstration, not filtered application data. General mesh routing, arbitrary UART mask upload, individual sensor/memory interfaces and a production CPU control contract remain future work.

## Validation
6000-cycle comparison-bank scoreboard; original VIO wrapper integration; UART end-to-end simulation with accelerated divider8 and actual divider434; serial packet parser/corruption checks; Yosys synthesis and check -assert. Three UART runs each return exact expected counters and valid checksums. Generated UART TX baud is50MHz/434, approximately115207baud.

Readiness requires successful routing and frame/bitstream assembly, review of resulting diagnostics and preservation of source/bitstream hashes. Hardware verification is subsequent work. The README and report contain the final checkpoint; do not infer hardware results from simulation.

## Final build checkpoint — 2026-10-26
Ready for experimental volatile FPGA load. artifacts/mcpu_uart.bit is11443715 bytes, SHA256 b2b23e593b9dbb16639e1a9f0163ed6629da300779b1853614066d527b9f635b. Source hashes were checked against the actual synthesis inputs after copying to the workspace. Routed design targets50MHz; final tool-estimated maximum57.92MHz. Assembly returned0 with no diagnostics. Native bitread parsed2860890 configuration words /28292 frames and recovered388194 set configuration bits. These are file/tool checks, not hardware readback or vendor timing signoff.

Router reports seven unrouted CARRY4 DI pins whose corresponding S inputs are permanently1, making DI unselected; no constant holdouts were accepted or forced. They are reported don't-care pins rather than functional unrouted connections. No --force, --timing-allow-fail, or --allow-const-holdouts flags used. The router's first attempt rejected grouped-port IOSTANDARD syntax; fixed by individual per-port constraints and rerouted successfully. Optional packaged bit2fasm wrapper failed because its Python shell=True path references a missing Nix store shell; did NOT change system shell paths. Bypassed its wrapper by executing native bitread directly, which passed. Full FASM round-trip equivalence is not claimed.

program_uart.tcl explicitly loads ONLY volatile FPGA configuration through the observed DigilentXXXXXXXXXXXX target and xc7k325t_0 device. It has been prepared but NOT executed. No configuration flash is written. To use it later, run Vivado -mode batch -source program_uart.tcl from the project folder; host power-cycle restores the prior flash design. Connect CH340 UART to Windows and determine the COM port before running run_uart.ps1. JTAG detection independently passed again after reboot. No physical filter counters, CPU performance, energy or external-memory bandwidth measurements yet. Original VIO variant remains license-blocked; UART variant supersedes that blocker.

## Physical hardware checkpoint — 2026-10-26
User authorized proceeding with programming and testing. Hash-checked bitstream loaded through Vivado Hardware Manager into the XC7K325T volatile configuration; Vivado exited0 and reported End of startup status: HIGH. Program log preserved in logs/program_uart.log. No flash operations issued. Board now runs MCPU UART prototype until power-cycle or reconfiguration.
CH340 identified as COM5 (VID_1A86/PID_7523). Executed run_uart.ps1 -Port COM5. All three physical responses passed packet magic/version/checksum/mode/shift and exact counter checks. At shift10, each run reported65536 cycles and524288 input values: bypass524288 forwarded (1x), filter512 forwarded (1024x), zero-mask256 forwarded (2048x, first observations only). Saved actual observed values in artifacts/hardware-results.json. This is a physical FPGA synthetic filtering result, not a host CPU benchmark. Counters are device-reported; nominal50MHz clock not independently measured. No energy measurement, independent external input source, arbitrary event data transfer, storage bandwidth or general application acceleration tested. Research framework/mesh remains incomplete. All relevant serial and hardware sessions closed after checks; FPGA retains the final zero-mask run configuration/counters.

Current on-device design supersedes this older variant: see stream-v2/README.md for externally supplied data, exact returned-value validation, malformed-request tests and measured limits. Previous logs remain historical evidence.
