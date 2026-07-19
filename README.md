# Intel 8085 CPU Cores

Three [Intel 8085A](https://en.wikipedia.org/wiki/Intel_8085) CPU experiments in Verilog. The original system targets the [iCE40 UP5K](https://www.latticesemi.com/Products/FPGAandCPLD/iCE40UltraPlus); core-performance work is also measured on ECP5 and AMD Kria K26 so UP5K routing does not dictate every architectural decision.

## Project Vision

This started as a project to evaluate [Google XLS](https://google.github.io/xls/), especially in combination with AI coding tools. The target was chosen because of the [TRS-80 Model 100](https://en.wikipedia.org/wiki/TRS-80_Model_100) and [small-C](https://github.com/apullin/small-c).

The goal was to build a working 8085 core that fits in a cheap/easy-to-use FPGA and could eventually be deployed on a DIP40 package adapter PCB, nominally making a drop-in replacement for the original chip. Or at least a quirky, anachronistic breadboard computer.

The iCE40 UP5K is the primary target because it is well supported by the [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build). In the small-package version, it has _just_ enough pins to implement a 40-pin CPU, and enough LUTs and SPRAM for a full "SoC."

(silly stretch goal - an 8085duino)

## Why the 8085?

The 8085 occupies an interesting place in computing history, as it's still early, as integrated CPUs were being rapidly iterated, but there's still a clear lineage from the true original commercial microprocessor:
4004 (1971) &rarr; 8008 (1972) &rarr; 8080 (1974, of Altair 8800 fame) &rarr; 8085 (1976) &rarr; 8086 (1978)

The 4004 was the true progenitor -- the first commercial microprocessor. Revs to the 8008, 8080, and then 8085 were all improvements towards usability. And it's the last waypoint before the [Intel 8086](https://en.wikipedia.org/wiki/Intel_8086), which established the Intel x86 kingdom.

Fun fact: The 8085 was also [cloned by the Soviets](https://en.wikipedia.org/wiki/KR580VM80A) (as the KR1821VM85), a testament to its importance during the Cold War tech race.

## CPU Cores

### i8085 -- FSM Core (`i8085/`)

The original core, generated from [Google XLS](https://google.github.io/xls/) DSLX and then hand-optimized for parity-based flag computation to save ~450 LUTs. Uses a 16-state FSM architecture: a large combinational execute unit computes all next-state signals in one cycle, with a sequential wrapper handling fetch, decode, and memory sequencing.

- All 244 documented 8085 opcodes
- 10 undocumented instructions (DSUB, ARHL, RDEL, LDHI, LDSI, RSTV, SHLX, LHLX, JNX5, JX5)
- V (overflow) and X5 (undocumented) flags with correct PSW packing
- Full interrupt system (TRAP, RST7.5, RST6.5, RST5.5, INTR)
- RIM/SIM instructions with interrupt masks
- Serial I/O (SID/SOD)
- ROM/RAM bank registers via I/O ports
- **62 tests passing**

| File | Description |
|------|-------------|
| `i8085/i8085_core_parity_opt.v` | Combinational execute unit (~700 lines, hand-optimized from XLS) |
| `i8085/i8085_cpu.v` | 16-state FSM: fetch, decode, execute, memory sequencing (~630 lines) |
| `i8085/i8085_decode.v` | Instruction length and memory access classifier |

### n8085 -- Experimental Throughput Core (`n8085/`)

An experimental 3-stage pipelined reimplementation for throughput work. It is binary-compatible with `i8085`, but it is the line where more aggressive microarchitectural changes are expected to land.

```
 IF Stage          ID Stage              EX Stage
 ┌───────────┐     ┌──────────────┐     ┌─────────────────┐
 │ PC manage │     │ Opcode decode│     │ ALU operation    │
 │ 4-byte    │────>│ Register read│────>│ Register write   │
 │ prefetch  │     │ Forwarding   │     │ Memory/IO access │
 │ buffer    │     │ Branch eval  │     │ Flag update      │
 └───────────┘     └──────────────┘     └─────────────────┘
```

- Same instruction set as i8085 (including all undocumented instructions)
- 4-byte prefetch buffer with variable-length instruction assembly
- Data forwarding (EX &rarr; ID) to reduce stalls
- Branch condition evaluation in ID stage (single-cycle branch resolution)
- Multi-cycle memory ops for SHLX (2-phase write), LHLX (3-phase read)
- **66 tests passing**

| File | Description |
|------|-------------|
| `n8085/n8085_cpu.v` | 3-stage pipelined CPU (~1200 lines) |
| `n8085/n8085_alu.v` | 8-bit ALU with overflow detection (~200 lines) |
| `n8085/n8085_decode.v` | Combinational decoder: 10 undoc + all standard ops (~500 lines) |

### m8085 -- Clean-Sheet Performance Core (`m8085/`)

The latest performance experiment. Despite the original clean-sheet intent, the current revision is a serialized buffered frontend around the mature XLS-derived combinational execute block; `m8085_alu.v` and `m8085_decode.v` are not currently instantiated. It runs the full tested ISA and uses a 7-byte instruction buffer plus a tiny loop-target restart buffer. This honest baseline is now the starting point for timing-driven refactoring rather than a finished pipeline.

- Same top-level CPU interface as the other cores
- Binary-compatibility target, not cycle-accuracy target
- `DESIGN_SPEC.md` captures the architectural constraints and phase plan
- Full compare coverage currently passes the repo's broad architectural suite, including the undocumented opcodes already covered by `i8085`
- Still measured as a distinct core: `make test-m8085`, `make test-m8085-compare`, `make bench-m8085`, `make synth-m8085`, `make perf-summary-m8085`
- `doc/PERFORMANCE_PROFILE.md` records where the current benchmark cycles go;
  `doc/COMPATIBILITY_GAPS.md` records behavior not covered by that score

```bash
make test-m8085
make test-m8085-compare
make bench-m8085
make synth-m8085
make perf-summary-m8085
```

### Undocumented 8085 Instructions

Both cores implement the [10 undocumented 8085 instructions](http://www.righto.com/2013/02/looking-at-silicon-to-understanding.html), verified against the original silicon analysis:

| Opcode | Mnemonic | Operation |
|--------|----------|-----------|
| `08` | DSUB | HL = HL - BC (16-bit subtract, all flags) |
| `10` | ARHL | Arithmetic shift right HL (sign-extended) |
| `18` | RDEL | Rotate DE left through carry |
| `28` | LDHI _d8_ | DE = HL + immediate byte |
| `38` | LDSI _d8_ | DE = SP + immediate byte |
| `CB` | RSTV | If V flag set: RST 8 (CALL 0040h) |
| `D9` | SHLX | Store HL to address in DE |
| `DD` | JNX5 _a16_ | Jump if X5 flag = 0 |
| `ED` | LHLX | Load HL from address in DE |
| `FD` | JX5 _a16_ | Jump if X5 flag = 1 |

**PSW byte format:** `{S, Z, X5, AC, 0, P, V, CY}` -- V is bit 1 (overflow), X5 is bit 5 (set by INX overflow / DCX underflow).

### Shared Infrastructure (`shared/`)

Memory subsystem used by the MCU configurations. The SPI flash cache provides transparent read access to external SPI NOR flash, with bank switching for up to 8 MB of ROM.

| File | Description |
|------|-------------|
| `shared/memory_controller.v` | Unified memory routing (SPRAM, SPI flash, peripherals) |
| `shared/spi_flash_cache.v` | SPI flash controller with 2KB direct-mapped cache |
| `shared/spi_engine.v` | Low-level SPI protocol handler (JEDEC 0x03 read, Mode 0) |
| `shared/cache_logic.v` | Cache hit/miss logic (generated from XLS) |

**SPI flash cache performance:**

| Scenario | Cycles |
|----------|--------|
| Cache hit | 2 |
| Cache miss (critical word first) | ~80 |
| Cache miss (full 64-byte line fill) | ~1100 |

**Bank registers** (directly supported by the CPU via I/O ports):

| Port | Bits | Function |
|------|------|----------|
| `0xF0` | 8 | ROM bank select (256 banks x 32KB = 8MB flash) |
| `0xF1` | 2 | RAM bank select (4 banks x 32KB = 128KB SPRAM) |

## MCU System Integration (`mcu/`)

Two MCU configurations wrap the i8085 core with memory, peripherals, and I/O for the iCE40 UP5K SG48. These may move to a separate repo in the future.

```
┌─────────────────────────────────────────────────────────────┐
│  i8085sg / i8085sv  MCU                                     │
│                                                             │
│  ┌──────────┐  ┌─────────────┐  ┌────────────────────────┐ │
│  │ i8085_cpu│  │  memory_    │  │  Peripherals           │ │
│  │  (FSM)   │──│  controller │──│  GPIO, UART/SPI, I2C   │ │
│  │          │  │             │  │  Timers/PWM, imath     │ │
│  └──────────┘  │  4x SPRAM   │  │  vmath (SV only)       │ │
│                │  SPI flash  │  └────────────────────────┘ │
│                │  cache      │                              │
│                └─────────────┘                              │
└─────────────────────────────────────────────────────────────┘
```

| Config | Description | Peripherals |
|--------|-------------|-------------|
| **i8085sg** | System General | 2x UART/SPI, 12 GPIO, 4 PWM, I2C, imath (2 DSP) |
| **i8085sv** | System Vector | 1x UART/SPI, 8 GPIO, timer, vmath DMA (4 DSP, for ML inference) |

**Memory map** (both configs):

```
0x0000-0x7EFF   Internal SPRAM (32KB per bank, 4 banks via port 0xF1)
0x7F00-0x7FFF   Peripheral registers (memory-mapped)
0x8000-0xFFFF   SPI flash cache (32KB per bank, 256 banks via port 0xF0)
```

**Resource usage** (iCE40 UP5K, 5280 LCs total):

| Config | LCs | DSP | SPRAM | EBR | Fmax |
|--------|-----|-----|-------|-----|------|
| i8085sg | ~5300 (100%) | 2 | 4 | 4 | ~26 MHz |
| i8085sv | ~5500 (104%) | 4 | 4 | 4 | ~22 MHz |

_Note: Both configs currently exceed the UP5K LC budget after the undocumented instruction additions. SG is 39 LCs over; SV needs further optimization or a move to Lattice Radiant for better packing._

### Building

Requires [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) (Yosys + nextpnr).

```bash
cd mcu
make -f Makefile.synth sg             # Synthesize System General
make -f Makefile.synth sv             # Synthesize System Vector
make -f Makefile.synth summary        # Show timing comparison
make -f Makefile.synth sg-seedsearch  # Search for better PnR seed
```

See `doc/README_MCU.md` for the full peripheral register map.

## Running Tests

```bash
# m8085 smoke tests
iverilog -o m8085_test m8085/m8085_tb.v m8085/m8085_cpu.v m8085/m8085_decode.v \
    m8085/m8085_alu.v i8085/i8085_core_parity_opt.v i8085/i8085_decode.v \
    n8085/n8085_mem_sim.v
vvp m8085_test

# n8085 pipelined core (66 tests)
cd n8085
iverilog -o n8085_test n8085_cpu.v n8085_decode.v n8085_alu.v n8085_mem_sim.v n8085_tb.v
vvp n8085_test

# i8085 FSM core (62 tests, uses n8085 memory sim)
iverilog -o i8085_test i8085/i8085_cpu.v i8085/i8085_core_parity_opt.v \
    i8085/i8085_decode.v n8085/n8085_mem_sim.v n8085/i8085_compare_tb.v
vvp i8085_test
```

## Measuring Core Fmax

```bash
make synth-n8085
make synth-i8085
make synth-summary
make perf-summary
```

Those commands run a fresh timing-driven UP5K implementation. See
[`PERFORMANCE_METHOD.md`](PERFORMANCE_METHOD.md) for ECP5 seed sweeps, remote
K26/Vivado runs, result manifests, and why simulator throughput cannot predict
FPGA Fmax. `doc/SYNTHESIS_BASELINES.md` records the first routed comparison
across UP5K, ECP5, Nexus, and K26.

## Repository Structure

```
i8085/          FSM-based CPU core (active)
n8085/          Experimental throughput CPU core + testbenches (active)
m8085/          Current buffered performance experiment
scripts/synth/  Reproducible multi-target place-and-route flows
shared/         Memory subsystem (SPI cache, memory controller)
mcu/            MCU system integration (i8085sg, i8085sv, peripherals)
test/           System-level testbenches (blinky, timing)
legacy/         Original XLS sources, old wrapper, old FPGA targets
doc/            Reference documentation
```

## Legacy / XLS Origins

The `legacy/` directory preserves the original XLS DSLX sources, the auto-generated wrapper, and FPGA target configurations for iCE40 UP5K (DIP40, DIP40+), HX8K, and ECP5. These are no longer the active development path but document the project's history as an XLS evaluation.

## License

MIT
