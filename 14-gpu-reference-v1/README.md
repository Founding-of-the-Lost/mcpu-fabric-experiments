# 14 - GPU reference (v1)

A side experiment: the basic MCPU step (compare old and new value under a mask, flag changes above a threshold) as a hand-written PTX kernel, driven from Rust through the NVIDIA driver API.

**Result (RTX 3080 Ti):** 21,234,700 per-record results matched the Rust scalar version across five batch sizes and four change densities. A deliberately wrong kernel was rejected. Warm launches took 0.11-0.21 ms per million records, but transfer overhead was about 1.8-2 ms.

**Caveat:** exploratory timings, not a controlled CPU/GPU/FPGA comparison. It only covers this one primitive, not the node graph.

## Files
- `src/main.rs`, `src/compare.ptx`, `Cargo.toml`.
- `artifacts/VALIDATION.json`, `logs/`.
- `NOTES.md` - original lab notes.

Windows only. Needs an NVIDIA GPU and driver; no CUDA toolkit needed. `cargo run --release`.
