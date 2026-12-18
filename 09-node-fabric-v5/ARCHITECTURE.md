# Node-fabric v5 architecture

```mermaid
flowchart LR
  CPU[CPU / Rust client] --> SH[Shadow descriptors and memory windows]
  SH -->|atomic COMMIT| CF[Active network + generation]
  CPU -->|UART writes| MEM[32 retained BRAM banks / 128 KiB]
  MEM --> ROUTE[Programmable operand routing]
  CF --> ROUTE
  IMM[Constants / logical epoch] --> ROUTE
  ROUTE --> MASK[Operand masks and relevance comparison]
  MASK --> ALU[16 parallel configurable node ALUs]
  ALU --> STATE[Retained node outputs]
  STATE -->|previous-tick values| ROUTE
  STATE --> PUB[Changed / triggered publication masks]
  PUB --> Q[16-frame tagged FIFO]
  Q -->|pop prepared values| CPU
  Q -->|full: stop before next tick| MASK
```

The routing is a synchronous selectable fabric, not a combinational graph evaluator. All node outputs commit together. A chain of three nodes needs three ticks for a newly loaded value to reach its final node. Feedback reads previous outputs, providing explicit state rather than an accidental combinational loop. Relevance caches compare masked operands; epoch/always flags express dependencies beyond raw input equality. Configuration commits invalidate all caches, retaining state and tagging new output with a new generation.

Tick stages: memory LOAD, source CAPTURE, operand SELECT, relevance DECIDE, ALU CAPTURE, state/output COMMIT. All enabled nodes share these six clocks. Suppression avoids unnecessary scheduled captures and output publications; it does not shorten this fixed tick schedule. No power or general throughput advantage follows from suppression counters alone.

The memory interface has one read window per bank and a shared configurable per-run row step. This supports parallel retained-memory sources with different starting addresses; it is not32independent asynchronous queues or a general external-memory crossbar. The board transport loads source data between runs. Adding concurrent physical sources is a separate adapter integration.

Shadow configuration cannot partially affect an executing network. Old queued frames preserve their original generation after a commit. A full queue pauses at a completed-tick boundary and returns remaining work; an explicit reset discards state/queued frames. Diagnostic sink mode intentionally discards frames and must not be presented as lossless stream delivery.

The Rust Client can control persistent sessions without the reference model. The CLI adds oracle checking for reproducible tests and resets at the beginning of each configuration file. Prepared frame entries are the node IDs selected by the publication mask; unused values in the fixed debug packet are not useful output. This revision does not implement packed variable-length wire frames.