# Incremental integer inference on Kintex-7

This experiment tests the MCPU hypothesis on a trained 64 -> 32 ReLU -> 10 classifier. The host trains the model offline. The FPGA retains exact integer preactivation sums and updates them from changed pixels, then propagates changed quantized activations. Both execution modes use the same serialized MAC datapath. Training does not run on the FPGA.

The ordinary baseline already caches identical frames and skips zero-valued operands. Incremental execution skips zero deltas. This measures one hardware architecture against itself under two update policies; it is not a CPU/GPU benchmark or an energy measurement. The design currently favors a clear shared datapath over maximum FPGA throughput. It does not yet push the chip's compute capacity to its limits.

## Data and arithmetic contract

Official UCI digit split: 3,823 training examples and 1,797 held-out examples from different writers. See data/ATTRIBUTION.md. No held-out values calibrate quantization. Seed 1729, one 32-unit ReLU hidden layer, training-only early stopping. Signed 8-bit weights; signed 32-bit bias, accumulator and output score; 5-bit nonnegative pixel values; unsigned 8-bit clipped hidden activation. Activation is clamp(max(acc,0) >> 5, 0,255), tie breaks to the lowest class index. Exported worst-case accumulator bounds are below signed 32-bit range.

Incremental execution retains the *unrounded* first-layer sums. It finishes all pixel deltas before rounding activations, then propagates activation deltas. This ordering is required for exact agreement. Each scenario resets state. Zero frames still evaluate bias activations on first observation.

The integer model gets 1,722/1,797 (95.83%) correct on the held-out split; float gets 1,724/1,797. Accuracy describes real unmodified digit images only. Intermediate drawings, arbitrary pixel perturbations and extreme transitions have label 255 (unscored).

## Validation and measurements

The independent Rust implementation recomputes every first-layer sum, activation, output score and prediction and matches the exported NumPy reference on all 2,705 frames, for both execution modes. Its unit tests cover clipping, negative deltas, bias-only initial frames, class ties and 4,096 dense transitions. Formatting and strict Clippy pass on Windows. This is not cross-platform validation.

The RTL checks every neuron state against embedded teacher ROMs after each frame. Teacher checks, scenario initialization and UART reporting are outside the compute cycle counter. Input fetch/change detection, ordinary per-frame accumulator initialization, MAC execution, quantization and argmax are inside. Both modes fetch the same embedded images. Reported cycles therefore describe internal inference only, not total wall-clock or deployment input-transfer time.

Physical FPGA measurements: all 30 runs (three repetitions per mode and scenario) matched the complete RTL simulation with zero internal state mismatches. Total 16,230 frame inferences; accuracy uses 1,797 unique held-out images.

| Sequence | Frames | Ordinary cycles | Incremental cycles | Ordinary / incremental |
| --- | ---: | ---: | ---: | ---: |
| Unrelated held-out digits | 1,797 | 5,178,301 | 5,810,357 | 0.891x |
| Identical image | 128 | 20,654 | 20,622 | 1.002x |
| Single-pixel changes | 256 | 1,028,276 | 191,984 | 5.356x |
| Progressive drawing | 520 | 495,444 | 245,224 | 2.020x |
| Extreme transitions | 4 | 11,116 | 15,264 | 0.728x |

Physical logs and decoded packets are in logs/physical-tests.log; artifacts/physical-summary.json contains the numerical summary. The tiny identical-frame difference is one ordinary initialization cost, not a meaningful sustained advantage. The perturbation/drawing sequences are synthetic temporal workloads, not a natural video benchmark. Denser transitions can increase work because subtracting an old nonzero value also costs arithmetic.

## Layout and reproduction

- tools/train_export.py: offline Python worker; reads data/optdigits.zip, writes model/*.hex, model.json, config.vh, scenarios.json and training-metrics.json. Only training data determine weights/scales. Requires NumPy and scikit-learn; exact observed versions recorded in metrics. Generated outputs are retained, because training library/platform updates may change results despite a fixed seed.
- host/: dependency-free Rust independent reference and Windows physical runner. Run `cargo run --release -- MODEL_DIRECTORY` for reference verification. `--hardware COM5` runs 30 comparisons after explicitly programming the matching bitstream. It asserts exact counts, states fingerprint, CRC, command identity, sequence, completion and zero internal errors. It repeats snapshot queries and checks unknown commands have no effect.
- rtl/ml_engine.v: shared inference datapath, autonomous image ROMs, internal teacher checks.
- rtl/ml_top.v: command/report wrapper; rtl/mcpu_uart.v: preserved project UART implementation.
- tests/: complete engine replay, real UART wire-level integration and deliberate reference/weight corruption tests. Faults must be detected; restored clean execution must pass.
- build.sh: isolated /opt/mcpu-ml-v1 build using the previously installed openXC7 tools. Only proceeds to bitstream assembly when the JSON timing report has clocks, a >=50 MHz constraint and achieved frequency >= constraint. nextpnr exit status alone is insufficient.

Authoritative sources live in this share. Windows TEMP and /opt/mcpu-ml-v1 are disposable staging/build copies. /opt/mcpu-ml-tools is an isolated Python environment. Older project tools/builds remain separate. Builds and simulations do not program the board. No flash writes or external DDR3 initialization are involved.

## UART contract v1

115200 baud, 8N1. Byte commands 0..9 start scenario (command >> 1) in ordinary (even) or incremental (odd) mode when idle. Scenarios are held-out, repeats, pixel changes, drawing, extreme, in that order. Busy hardware ignores start commands. Byte 0x80 returns a snapshot; other commands have no effect. This is a bounded bench protocol, not a general streaming/configuration interface. Start bytes have no CRC; the host verifies the accepted command and sequence in each response.

Each response is 64 bytes, little endian. Bytes 0..3 are MCL1, byte 4 command, byte 5 busy, 6..7 completed frames, 8..15 compute cycles, 16..19 layer-1 MACs, 20..23 layer-2 MACs, 24..27 identical-frame hits, 28..31 internal mismatch count, 32..35 correct labeled predictions, 36..39 rolling internal-state fingerprint, 40..41 requested count, 42..43 first frame, 44..47 model/protocol tag 0x17290325, 48..51 run sequence, 52..61 zero reserved. Bytes 62..63 are CRC16-CCITT-FALSE of bytes 0..61, stored low byte first. CRC detects transport corruption; the 32-bit tag is an identifier, not a cryptographic model hash. Source/model/bitstream SHA256 files provide artifact identity.

## Limits

This establishes feasibility of exact incremental inference for a small fully-connected model. It does not establish automatic dependency handling for arbitrary programs, removal of drivers, scalable GPIO performance, memory bandwidth gains, external-memory coherence, model training acceleration, or system energy savings. No PCIe is required for this experiment. A real deployment must account for getting images into memory, output delivery, state invalidation on model/configuration changes, and workload-specific sparsity. The small design does not prove a 1,000x benefit.

Original code distribution licensing is undecided; dataset attribution and tool provenance are documented separately. No external ML framework RTL was imported.
The physically tested bitstream SHA256 is bae6c423cb7edb3eed4ccdeeeea22c3da1ce4dafe63449a75039703011045f35. Vivado reported startup HIGH after volatile programming. The board remains loaded with this experiment; flash was not modified. At50MHz the pixel-change sequence takes20.566ms ordinary versus3.840ms incremental internal compute. Router estimate94.89MHz is a timing estimate; hardware was tested at50MHz only. Synthesis mapped2DSP48E1 (the shared neural MAC plus address arithmetic),193RAMB18E1 and50RAMB36E1. Most embedded memory is test/teacher data. The model and routing are fixed at build time: runtime-programmable weights/topology are future work.
