# new8085 - High-Performance 8085 Core

Pipelined 8085 implementation (j8085) targeting software compatibility with
improved cycle efficiency. Based on the j8085 3-stage pipeline design.

## Architecture

The j8085 implements a 3-stage pipeline:

```
┌─────────────────────────────────────────────────────────┐
│  IF Stage: Instruction Fetch                            │
│  ├── PC management                                      │
│  ├── 4-byte prefetch buffer                             │
│  └── Variable-length instruction assembly               │
├─────────────────────────────────────────────────────────┤
│  ID Stage: Instruction Decode                           │
│  ├── Opcode decoder                                     │
│  ├── Register file read                                 │
│  ├── Data forwarding (EX→ID)                            │
│  └── Branch condition evaluation                        │
├─────────────────────────────────────────────────────────┤
│  EX Stage: Execute + Writeback                          │
│  ├── ALU operation                                      │
│  ├── Register writeback                                 │
│  ├── Memory/IO access                                   │
│  └── Branch resolution + pipeline flush                 │
└─────────────────────────────────────────────────────────┘
```

## Synthesis Comparison

| Metric | HP (Pipelined) | FSM (Original) | Change |
|--------|----------------|----------------|--------|
| LUT4   | 2,021          | 1,639          | +23%   |
| DFF    | 393            | 235            | +67%   |

## Cycle Count Comparison

### Software Benchmarks (realistic workloads)

| Benchmark | HP Cycles | FSM Cycles | Speedup |
|-----------|-----------|------------|---------|
| Bubble Sort (8 elem) | 1869 | 2226 | 1.19x |
| Division (100÷7) | 321 | 387 | 1.21x |
| Linear Search | 225 | 263 | 1.17x |
| Memory Copy (16 bytes) | 494 | 623 | 1.26x |
| Fibonacci (fib(10)) | 496 | 603 | 1.22x |
| **Total** | **3405** | **4102** | **1.20x** |

### Unit Test Samples

| Test | Description | HP Cycles | FSM Cycles | Speedup |
|------|-------------|-----------|------------|---------|
| 1    | NOP→HLT     | 8         | 11         | 1.38x   |
| 6    | ADD B       | 20        | 25         | 1.25x   |
| 11   | CMA         | 14        | 18         | 1.29x   |
| 16   | JMP forward | 22        | 15         | 0.68x   |
| 19   | Loop 3x     | 52        | 55         | 1.06x   |

**Key observations:**
- **Overall: 1.20x speedup** on real software workloads
- Register-to-register ops: ~1.2-1.4x faster
- Memory-intensive ops (copy, sort): ~1.2x faster
- Branches: Often slower due to pipeline flush (0.7-0.8x)

## Why Less Speedup Than TMS9900HP?

The TMS9900 achieved 10-50x speedup primarily because its workspace registers
live in memory, and the HP core added a register cache. The 8085 already has
on-chip registers, so there's no similar opportunity.

The pipelining benefit is modest because:
1. The FSM core already has some pipelining (decode stage)
2. Branch mispredictions flush the pipeline (expensive)
3. Memory operations still dominate execution time

## File Structure

```
new8085/
├── src/
│   ├── j8085_cpu.v       # 3-stage pipelined CPU (1091 lines)
│   ├── j8085_alu.v       # Hand-written ALU (190 lines)
│   └── j8085_decode.v    # Instruction decoder (462 lines)
├── ref/
│   ├── i8085_cpu.v       # Original FSM CPU (627 lines)
│   ├── i8085_decode.v    # Original decoder
│   └── i8085_core_parity_opt.v  # XLS-generated core
├── verify/
│   ├── j8085_tb.v        # HP testbench (50 tests)
│   ├── i8085_compare_tb.v # FSM comparison testbench
│   ├── benchmark_tb.v    # Software benchmarks (HP core)
│   ├── benchmark_fsm_tb.v # Software benchmarks (FSM core)
│   ├── j8085_mem_sim.v   # Memory simulator
│   └── Makefile          # Test automation
└── Makefile              # Synthesis automation
```

## Running Tests

```bash
# Run HP core unit tests (50 tests)
cd verify && make test_hp

# Run FSM core unit tests (for comparison)
cd verify && make test_ref

# Run software benchmarks on both cores
cd verify && make bench

# Run benchmarks on HP core only
cd verify && make bench_hp

# Run benchmarks on FSM core only
cd verify && make bench_ref

# Synthesis stats comparison
make stats
```

## Verification Status

All 50 unit tests pass on both cores:
- Basic ops (MOV, MVI, ALU)
- Memory ops (LDA, STA, LDAX, STAX, LHLD, SHLD)
- Stack ops (PUSH, POP, CALL, RET, XTHL)
- Branches (JMP, Jcc, PCHL)
- 16-bit ops (INX, DCX, DAD, XCHG)
- I/O (IN, OUT)
- Interrupts (EI, DI, RIM, SIM)

All 5 software benchmarks pass on both cores:
- Bubble Sort (8 elements)
- Integer Division (repeated subtraction)
- Linear Search (array lookup)
- Memory Copy (16 bytes)
- Fibonacci (iterative fib(10))

## License

Same as original cpu8085 project.
