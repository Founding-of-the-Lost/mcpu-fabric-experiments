# Optional GPU state-reference experiment

Windows-only Rust executable using the installed NVIDIA CUDA driver and a newly written PTX kernel. No CUDA toolkit, Python ML package or imported implementation required. Distribution licensing remains undecided.

Each independent record contains previous value, new value, relevance mask and threshold. Output preserves the16-bit new value, adds a masked-change flag and adds a changed-and-above-threshold flag. This is a small reference primitive, not the complete MCPU graph, dependency scheduler, temporal model or RTL simulator.

Real RTX3080Ti runs compare every output against optimized Rust scalar calculations. Five batch sizes1/257/65537/1048576/4194304 and four change densities0/1/50/100 percent passed. Nonmultiples of256 check the kernel's out-of-bounds guard. A separately compiled incorrect GPU predicate was rejected at record0. Raw timings include upload, launch+synchronize, download and CPU-reference calculation separately; setup/JIT is also reported. Generation and output comparison are outside those individual timings. These are exploratory measurements, not a controlled CPU/GPU speed comparison. First dispatch and startup are substantially more expensive than warmed dispatch.

Transfer/setup overhead can erase kernel savings. Future reuse should keep large reference datasets resident and batch enough work, while preserving independent RTL/hardware comparison. This tool is not wired into FPGA acceptance and does not accelerate place-and-route.

Build/test locally (do not execute from the network share): cargo fmt --check; cargo clippy --all-targets -- -D warnings; cargo test --release; cargo run --release -- 1048576. The count limit is16777216. Current tests were on Windows/NVIDIA only. Cargo has no external dependencies. CUDA allocations are explicitly freed on success; any error terminates the standalone process, allowing the driver to reclaim its context. Do not embed this prototype as a long-lived service without resource-lifetime handling.
