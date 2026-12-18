# 04 - Incremental classifier (v1)

A small digit classifier (64 -> 32 ReLU -> 10, 8-bit weights) runs on the FPGA. In incremental mode it keeps the exact hidden-layer sums and updates them only from pixels that changed. Training is done offline on the PC.

**Result (on hardware):** exact results on 16,230 inferences. Single-pixel changes took 5.356x fewer cycles than the normal (already cached) mode; progressive drawing about 2x.

**Caveat:** for dense or unrelated frames, incremental mode is slower (0.73-0.89x). This compares the FPGA with itself, not with a CPU or GPU. No energy measurement.

## Files
- `rtl/ml_engine.v`, `rtl/ml_top.v`; `tests/` - testbenches incl. fault tests.
- `tools/train_export.py` - trains the model and exports the hex files; `tools/summarize_physical.py`.
- `model/` - weights, biases and config. `frames.hex` and `gold_acc.hex` (over 500 KB) are left out; `train_export.py` regenerates them.
- `host/` - Rust host for the hardware runs.
- `artifacts/physical-summary.json`, `logs/` - results.
- `NOTES.md` - original lab notes.

## Data
The UCI "Optical Recognition of Handwritten Digits" dataset (`optdigits.tra`, `optdigits.tes`) is not included. Download it from the UCI Machine Learning Repository and put it in `data/` before running `train_export.py`. It is licensed CC BY 4.0 by its authors (Alpaydin and Kaynak). The files in `model/` (weights, labels, golden outputs) are derived from it and carry the same attribution: Alpaydin, E. & Kaynak, C. (1998), Optical Recognition of Handwritten Digits, UCI Machine Learning Repository, https://doi.org/10.24432/C50P49, CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). The dataset authors do not endorse this project.

Uses `../shared/`.
