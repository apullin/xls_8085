# Performance measurement

The optimization target is completed programs per second, not simulation speed
and not cycle count in isolation:

```
program throughput = implementation Fmax / benchmark cycles
```

Icarus or Verilator establishes architectural correctness and cycles per
benchmark. Verilator's host-side simulations per second is not an estimate of
FPGA Fmax. Fmax and area require synthesis followed by target-specific place
and route; synthesis alone omits routing delay, which is often dominant.

## Targets

- `ice40`: UP5K-SG48, Yosys and nextpnr, 50 MHz timing target.
- `ecp5`: nextpnr `--25k --package CABGA381 --speed 6`, Yosys and
  nextpnr, 100 MHz timing target. Override `ECP5_DEVICE`, `ECP5_PACKAGE`, and
  `ECP5_SPEED` to test another installed database configuration.
- `vivado`: Kria K26 `xck26-sfvc784-2LV-c`, Vivado 2025.2.1 on
  `pullin@peri`, 4 ns timing target by default.
- `radiant`: CertusPro-NX `LIFCL-40-7BG400I`, Radiant 2026.1 on
  `pullin@peri`, 4 ns timing target by default.

The timing targets are deliberately aggressive and timing failure is allowed.
This makes placement timing-driven even when the design cannot meet the target.
For nextpnr, the routed report's achieved Fmax is the measurement. For Vivado,
repeat the run at nearby clock periods: `period - WNS` is a useful estimate for
one implementation, but Vivado can produce a different placement when the
requested period changes.

The current low-I/O wrappers tie interrupt, SID, and RST 5.5/6.5 inputs low.
Results therefore characterize the no-interrupt benchmark configuration, not
the area of every feature with all external inputs left dynamic. They are still
valid like-for-like core comparisons because all three wrappers use the same
profile.

Place-and-route has seed noise. On the UP5K, five m8085 runs ranged from 20.50
to 21.77 MHz around a 21.44 MHz median. Hold the configuration fixed and use at
least five seeds before accepting improvements smaller than about five percent.

## Commands

Run one local nextpnr implementation:

```sh
scripts/synth/run_nextpnr.sh ecp5 m8085 1 100
```

Run all three cores across five seeds:

```sh
scripts/synth/run_nextpnr_matrix.sh ice40 1,2,3,4,5 50
```

Run one remote Vivado implementation and retrieve its reports:

```sh
scripts/synth/run_vivado_remote.sh m8085 4.0 xck26-sfvc784-2LV-c
```

Sweep multiple cores and requested periods sequentially on the remote host:

```sh
scripts/synth/run_vivado_matrix.sh i8085,n8085,m8085 4.0,3.5
```

Run a routed Nexus implementation through Lattice Radiant:

```sh
scripts/synth/run_radiant_remote.sh m8085 4.0 noretime core
```

`retime` is available as an explicit experiment. Treat its Fmax as provisional
until post-synthesis simulation or sequential equivalence checks the transformed
netlist; aggressive Synplify retiming can move or replicate hundreds of state
elements.

Collect all available summaries into one table:

```sh
scripts/synth/collect_results.sh build/synth
```

Every run writes raw synthesis and place/route logs, a machine-readable tool
report, a source/tool/configuration manifest, and `summary.tsv` below
`build/synth/`. Output paths include architecture, core, seed, and timing target
so changing a meaningful setting does not silently reuse an old result.

## Interpretation

Results are comparable within a target when the core wrapper, tool version,
part, timing target, and seed are held fixed. Absolute Fmax across vendors is a
useful deployment estimate, but it also includes differences in synthesis and
retiming. A candidate optimization should retain its cycle improvement and its
Fmax direction on more than one architecture before it is treated as a general
microarchitecture win.

The Vivado flow is out of context. It is appropriate for core comparisons, but
an absolute deployable clock still needs the CPU integrated with its clocking,
memory, and board constraints. The final system can be limited by those paths
even when the isolated core is faster.
