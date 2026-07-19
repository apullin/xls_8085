# Compatibility gaps and workload plan

The active tests establish substantial instruction behavior, but they do not
yet establish full 8085-system compatibility. This file makes the known gaps
explicit so performance work cannot hide them.

## Proven m8085 gaps

- Interrupt inputs are ignored. `int_req`, `int_vector`, and `int_is_trap` are
  currently folded into `unused_inputs`; an `EI; HLT` probe never acknowledged
  the interrupt or left HLT.
- `IN` samples `io_data_in` on the same edge that registers `io_port` and
  `io_rd`. A conventional combinational peripheral therefore returned stale
  data in a focused probe.
- Stores do not invalidate or snoop prefetched instruction bytes. A
  self-modifying test overwrote the next prefetched NOP with HLT, but m8085
  executed the stale NOP.
- Odd-address stack writes are not covered. The common simulation memory model
  assumes aligned word writes, and all current stack tests use an even SP.

The i8085 FSM is not an independent oracle for the first two areas: it does not
sample external `io_data_in`, and its interrupt redirect/decrement path does not
write the return address. Shared handwritten expectations or a separate
reference model are required.

## What the current suites cover

The five scored programs retire 633 instructions but cover only a few dozen
opcodes. They contain no CALL/RET/RST, PUSH/POP/XTHL, IN/OUT, interrupts, or
undocumented instructions. The 62-case m8085 comparison is broader and covers
all ten undocumented instructions plus one-shot call/stack cases, but it has no
IN/OUT or interrupt cases and shares the same generated execute block as i8085.

## Minimal next compatibility gate

Before treating a new executor or frontend as generally compatible, add shared
core-selectable tests for:

1. Maskable interrupt wake from HLT, EI delay, and TRAP under DI.
2. OUT and bank-port side effects plus a combinational IN peripheral.
3. Odd-SP CALL, PUSH, POP, and XTHL behavior.
4. Instruction-buffer coherence after a store to prefetched code.
5. Full register, PSW, PC/SP, memory-signature, I/O, and interrupt-ack checks.

Existing material can seed this work: n8085 tests 47–50 already cover several
interrupt and OUT cases; `test/bin_runner_tb.v` is the best three-core runner;
the blinky programs exercise nested calls and ISR save/restore patterns.

## Broader scored corpus

Keep the five small algorithms, then add separate call/stack, I/O stream,
interrupt service, and undocumented-instruction stress programs. Report each
workload independently and combine effective throughput (`Fmax / cycles`) with
a geometric mean so one artificially long loop cannot dominate the score.

The runner should emit cycles, retired instructions, CPI, opcode histogram,
taken redirects, fetch/data transactions, stack/I/O operations, and interrupt
count. Run deterministic memory-read latencies of 1, 2, 4, and 8 cycles; a core
that wins only for the current memory testbench should not be called generally
faster.
