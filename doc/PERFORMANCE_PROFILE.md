# Benchmark performance profile

This profile records the baseline at commit `df71d91` before new timing-driven
experiments. Scratch-only testbench monitors observed instruction start, PC,
opcode, internal phase, and bus state. All three cores retired the same
633-instruction trace, so the cycle comparison is apples to apples.

| Benchmark | Instructions | m8085 cycles | n8085 cycles | i8085 cycles |
|---|---:|---:|---:|---:|
| Bubble sort | 331 | 1,596 | 1,869 | 2,226 |
| Division | 64 | 226 | 321 | 387 |
| Linear search | 40 | 182 | 225 | 263 |
| Memory copy | 100 | 382 | 494 | 623 |
| Fibonacci | 98 | 343 | 496 | 603 |
| Total | 633 | 2,729 | 3,405 | 4,102 |

## Where m8085 cycles go

| State or activity | Cycles | Share |
|---|---:|---:|
| Issue | 633 | 23.2% |
| `EX_START` | 633 | 23.2% |
| Execute | 633 | 23.2% |
| Frontend request/wait | 373 | 13.7% |
| Frontend idle | 184 | 6.7% |
| Operand-read assert/wait | 222 | 8.1% |
| Memory-write hold | 46 | 1.7% |

The run executes 970 dynamic instruction bytes but only 110 unique code bytes.
There are 98 taken redirects: 63 loop-buffer hits and 35 misses. Disabling the
7-byte loop buffer raises the total from 2,729 to 3,482 cycles, a 27.6% loss.
This makes a streaming frontend, target-in-buffer reuse, a second target entry,
or a small instruction cache higher-value than isolated execute-stage changes.

A scratch experiment that skipped `EX_START` for no-read instructions saved
only 46 cycles, not the apparent 522-cycle opportunity: serialized instruction
fetch replaced the removed execute bubbles with frontend stalls. Fetch and
stage-overlap work therefore need to be designed together.

Two smaller observations are independently useful:

- Excluding HLT (`0x76`) from the shared `01???110` memory-read decode removes
  two cycles per benchmark, reducing the total to 2,719.
- Starting no-read instructions directly in execute reduces the total to 2,683,
  but should be reevaluated after the frontend can fetch concurrently.

## Scope warning

The suite dynamically exercises only 34 opcodes. It has no calls/returns,
stack-heavy program, interrupts, or I/O. It is a fast optimization workload,
not sufficient compatibility coverage by itself; the smoke and differential
ISA tests remain required for every candidate.
