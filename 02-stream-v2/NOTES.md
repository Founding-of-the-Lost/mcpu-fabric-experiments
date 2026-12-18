# Latest audit

See [audit/REPORT.md](audit/REPORT.md): extended physical tests passed, full comparison-bank RTL properties formally proven, five intentional mutations detected, UART timing and independent simulator checks passed. A host decoder validation gap was fixed and physical integration replayed. Performance remains workload-dependent and UART gives no end-to-end acceleration.

# MCPU full-data hardware validation (stream v2)

Status: PROGRAMMED AND PHYSICAL TESTS PASS, 2026-10-26. This supersedes the first counter-only demonstration. Startup flash is unchanged; power cycling restores the earlier startup design. The FPGA currently runs this version and is idle awaiting requests.

## What was demonstrated
A CPU-supplied stream is compared against retained state. Real changed addresses, lane identifiers, and 32-bit values are returned and checked against an independent Rust model. Unchanged data is suppressed; masked changes still update retained observations. Reset invalidates the retained state. Bypass publishes every lane. The complete request is validated before committing state/reset. Data includes independent lane values, repeated addresses, high bits, zeros, all-ones and changes back to prior values.

Physical suite:406 requests,100848 input lane values. Includes4096 seeded random updates with reset/mask/bypass changes and sequence wrap, full32-update wire bursts, a delayed host read, CRC corruption, invalid addresses/flags/version/count and truncated payload timeout, resynchronization, and verification that rejected requests preserve all32 retained addresses. Every expected event and actual returned value is compared, including the absence of suppressed events. UART CRC16 checks every response. Result details: artifacts/hardware-results.json; actual console output logs/hardware-tests.log.

RTL scoreboard:60 complete requests and13047 actual returned values, including random traffic and malformed-request behavior. PASS in logs/simulation.log. Existing comparison bank's separate randomized backpressure/reset simulation remains unchanged and applicable (same source hash). The delayed host read tests serial buffering, not electrical RTS/CTS or core backpressure. UART has no flow control; callers must use stop-and-wait.

Rust: five unit tests pass; cargo fmt and strict all-target Clippy pass on Windows. Host has no third-party crates. Original Win32 COM FFI configures115200/8N1; model/protocol code is separate from FPGA implementation. Native Windows build uses installed Rust1.78 GNU with self-contained rust-lld because default MSVC linker is absent. No global compiler or execution-policy settings changed. No macOS/Linux host validation claimed.

## Measured sparse case and limits
8192 externally supplied eight-lane updates =65536 scalar input values. Only263 scalar output values were needed, including initial state publication; approximately249.2x fewer values. Host sent273664 framed request bytes; responses occupied3729 bytes including metadata/CRC. Transactions took24.518989s over115200baud UART. These are observed physical results, not estimated counters.

On Intel Core i7-14700, a host-only microbenchmark of this same device-verified sparse trace measured median10442.79ns for the CPU reference and407.41ns for the prepared-event consumer, ratio25.632. Five timed trials per path, each at least50ms; native release optimization and std::hint::black_box. Reference skips entire unchanged rows before checking lanes; both paths produce identical order-dependent consumer digests. Buffers are already in RAM/cache, allocation and transport excluded, and the reference is not claimed to be the best possible CPU algorithm. This measures one synthetic consumer, not a real SLAM pipeline or general processor speedup.

The actual UART-assisted path is dramatically SLOWER than directly processing these RAM-resident inputs on the CPU. This prototype proves filtering correctness and reduction in downstream information, not a practical end-to-end accelerator. A direct input connection or substantially faster transfer path is needed before testing system-level acceleration. No energy/power, maximum sustainable source throughput, external storage/SRAM bandwidth, general mesh, GPIO scaling, or physical printing claim.

## Build and load
OpenXC7 tools/data and licenses are documented in ../OPENXC7.md. Build script uses /opt/mcpu-stream-v2 and cached /opt/mcpu-build/xc7k325tffg676.bin. Copy this directory's Verilog/constraints to that Linux build folder, then bash build.sh. Tool timing:65.99MHz estimated max, PASS at50MHz; slower -1 database used for vendor-listed -2 chip. No timing-fail/constant-holdout overrides. Four unselected carry DI pins (S=1) are reported as don't-cares, not functional unrouted connections. Bitread parses28292 configuration frames. Exact board revision schematic and independent clock measurement remain unavailable.

Reviewed bitstream artifacts/mcpu_stream.bit,11443717 bytes; SHA256 fc0f3a16b712f5b2652bb6bc072ed48f02a43ab1a1175d9d8376a9761489298f. Source hashes checked against synthesis inputs. program_stream.tcl targets only DigilentXXXXXXXXXXXX/xc7k325t_0 and loads volatile FPGA configuration; it has been executed successfully, log saved. No configuration-flash writes.

To repeat physical checks on the already loaded device, execute artifacts/mcpu-hardware-check.exe COM5. It owns the COM port only for the test and exits nonzero on mismatch/timeout. Commands reset retained data as part of testing. All random generation is deterministic from source seeds. Copying executable and logs is not a licensing decision for the broader project.

## Protocol contract
Request magic A5 5A, then version02, command01, sequence byte, flags byte (bit0 reset, bit1 bypass; other bits rejected), 32-bit LE compare mask, count1..32, then count records. Each record: address0..31, eight32-bit LE lane values. Finally CRC16-CCITT-FALSE (poly1021/initFFFF/no reflection/no final xor), little endian, covering bytes after magic through payload. Maximum1069 bytes. Bad count rejected immediately; other invalid fields/CRC rejected after consuming the declared request. An incomplete header/payload times out after20ms with no received byte. No state/reset commits on rejection. Magic resynchronization occurs between requests. Do not send a new request until the response completes; bytes during processing/transmission are not queued.

Response magic4D43, version02, sequence, status (0 success/1 CRC/2 invalid/3 timeout), accepted record count, event-record count, reserved zero. Each event record: input index, address, nonzero lane bitmap, followed only by the indicated32-bit LE values in ascending lane order. CRC16 over bytes after magic appended LE. Error replies accept zero and contain no events. Valid event records preserve input order and include every relevant transition; repeated addresses are processed sequentially. At most32 events /1130 response bytes. Responses are diagnostics/data, not the final extensible Rust host/core API.

## Remaining architectural work
This is a bounded eight-lane comparison bank with a test transport, not the full dynamic MCPU mesh. Comparisons use the previous accepted observation; alternative reference policies and dependency-aware computation need explicit future contracts. CPU can change mask/bypass and reset between requests; live topology changes and concurrent producers are not implemented. Current memory footprint is256 retained32-bit values, plus bounded packet storage. Final original-code distribution licensing remains undecided under repository instructions; no upstream source has been copied into this RTL/Rust implementation beyond preserving the earlier original bank/UART modules.

### Host source reproduction
From a LOCAL Windows copy of host/ run powershell.exe -NoProfile -ExecutionPolicy Bypass -File verify.ps1 for formatting/Clippy/unit/build checks using the existing GNU toolchain. Add -Hardware -Port COM5 only when stream-v2 is loaded and the intended UART is connected. This does not install tools or change global Rust settings. The script is a convenience wrapper around the actual commands used; artifact binary and source/test hashes are preserved independently.

