# m8085 Design Spec

## Goal

`m8085` is the blank-page 8085-compatible core. It is intended to replace the current throughput experiment as the place where aggressive microarchitectural work happens, while staying binary-compatible with the existing software stack.

The target is not cycle accuracy. The target is better real throughput on FPGA, measured as:

- fewer cycles when that is cheap
- higher Fmax when that is more important
- better combined wall-clock performance than `i8085`

## Non-Negotiables

- Keep the existing CPU external interface used by `i8085` and `n8085`.
- Stay binary-compatible with the 8085 instruction set, including the existing undocumented extensions already supported in this repo.
- Prefer explicit stalls over clever same-cycle forwarding.
- Keep stage boundaries registered.
- Avoid same-cycle combinational paths from execute results back into decode issue decisions.
- Avoid same-cycle memory-result forwarding.
- Accept branch penalties when that buys timing margin.
- Treat rare and awkward instructions as microcoded multi-cycle operations if that helps Fmax.

## Interface Contract

`m8085_cpu` must match the current core-level interface so it can drop into the existing test and MCU plumbing later:

- memory bus
- stack write bus
- I/O bus
- bank outputs
- interrupt inputs / ack
- debug/status outputs

This preserves swapability with the current top-level infrastructure and lets us compare cores directly.

## Architectural Direction

The current `m8085` direction is a simple buffered front-end plus a strictly registered execution stage:

1. `IF`
   - sequential byte fetch
   - small instruction buffer
   - no speculative cleverness beyond prefetching bytes
2. `ID`
   - registered instruction issue
   - operand selection from the architectural register file
   - no same-cycle dependency bypass
3. `EX/RETIRE`
   - execute from registered instruction inputs
   - commit at the stage boundary
   - branch resolution here, with front-end flush on taken branches

This is intentionally conservative. The current executable revision keeps that frontend/retire discipline, but reuses the existing XLS-derived execute semantics so the full ISA is available while the new frontend is measured and refined. It currently uses a 7-byte frontend buffer plus a tiny loop-target restart buffer for backward branches, aimed at cutting fetch restart bubbles in the small loops that dominate 8085 code. In practice that means the frontend can retain whole short loop bodies, including the 5-byte through 7-byte instruction n-grams that show up frequently in hand-written 8080/8085 assembly.

## Explicit Anti-Goals For Rev 0

- no EX-to-ID flag forwarding
- no EX-to-ID register forwarding
- no same-cycle branch resolution in decode
- no multi-source bus arbitration tricks
- no attempt to preserve original 8085 external cycle timing

## Planned Growth Path

### Phase 0

Bring up the blank-page frontend and retire structure against a narrow smoke subset.

Status: complete.

### Phase 1

Bridge that frontend onto the known-good XLS-derived execute semantics so the full architectural surface is available early:

- standard 8085 ISA
- documented memory, stack, and control-flow ops
- existing undocumented instructions and flags already modeled in this repo
- broad compare coverage against the `i8085` architectural testbench

Status: complete.

### Phase 2

Once correctness is anchored, selectively replace the reused execute-semantics path with timing-driven local implementations where measurement justifies it.

Focus areas:

- decode/operand preparation split from retire
- local execution of hot common ops
- simpler handling for rare or awkward instructions
- preserving the no-bypass / registered-boundary rules until the data says otherwise

### Phase 3

Only after correctness and stable measurement:

- scoreboarded issue
- selective forwarding
- front-end/decode overlap beyond the conservative baseline
- instruction fetch and data access decoupling

## Measurement Rules

Every meaningful change should be judged on:

- subset regression status
- full regression status once feature parity exists
- cycle counts on benchmarks
- measured FPGA Fmax
- combined throughput at measured Fmax

Optimizations that lower cycles while hurting Fmax enough to lose wall-clock performance are regressions.

## Current Status

Current `m8085` status:

- dedicated smoke regression passes
- broad architectural compare regression passes, including the undocumented instructions exercised in-tree
- real benchmark suite runs correctly
- synth measurement is wired in
- the current core is a valid full-ISA experimental implementation, not just a benchmark subset

The next optimization work should change measured wall-clock performance, not correctness scope. Coverage is now good enough that regressions should show up quickly.
