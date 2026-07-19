# m8085 local control-flow resolution

Date: 2026-07-19

Branch: `experiment/m8085-local-control-flow`

Base: `e4cc91f` (`research/multitarget-fmax`)

## Result

Resolving jumps, calls, returns, resets, and `PCHL` in the handwritten m8085
wrapper removes the generated executor's wide PC-result cone from the frontend
redirect path. The benchmark suite still takes 2,729 clocks, but routed Fmax
improves on every measured architecture.

| Target and method | Baseline Fmax | Candidate Fmax | Fmax / throughput change | Baseline area | Candidate area |
|---|---:|---:|---:|---:|---:|
| iCE40 UP5K, nextpnr, five-seed mean | 21.297 MHz | 22.203 MHz | +4.3% | 2,811 LC | 2,596 LC |
| ECP5 25k, nextpnr, three-seed mean | 70.688 MHz | 83.426 MHz | +18.0% | 3,433 comb | 3,041 comb |
| CrossLink-NX LIFCL-40, Radiant | 93.032 MHz | 122.880 MHz | +32.1% | 2,270 LUT4 | 2,118 LUT4 |
| Kria K26, Vivado best constraint sweep | 290.276 MHz | 372.439 MHz | +28.3% | 1,412 LUT | 1,408 LUT |

The iCE40 median changes from 21.445 to 21.988 MHz (+2.5%); its smaller timing
gain is close enough to placement noise that the area reduction is the more
confident UP5K result. The five individual baseline/candidate measurements are
21.199/22.776, 21.562/23.166, 21.775/21.483, 21.445/21.599, and
20.504/21.988 MHz.

The three ECP5 baseline/candidate measurements are 73.180/82.610,
69.037/84.645, and 69.847/83.022 MHz. ECP5 flip-flops remain 465. On Nexus,
registers change from 462 to 464 and slices fall from 2,061 to 1,885. Vivado's
retiming changes registers from 435 in the baseline's best run to 454 in the
candidate's best run, so that register difference should not be read as a
source-level state change.

Because cycles are unchanged, each Fmax percentage is also the projected
program-throughput improvement over the baseline m8085. Against the published
i8085 baseline on each target, projected m8085 throughput becomes approximately
1.40x on UP5K (seed 1), 1.61x on ECP5 (seed 1), 1.33x on Nexus, and 1.39x on
K26.

## Change

The XLS-derived execute block produces a complete next architectural state,
including a 16-bit next PC. Previously the wrapper detected redirects with:

```verilog
wire ex_pc_redirect = (next_pc != ex_next_pc);
```

That makes the executor's condition decode and wide PC mux part of the
frontend flush, loop-buffer lookup, and fetch-address path. The candidate
locally decodes the comparatively small control-flow subset, computes the
target from already available operands, and leaves the generated PC output
unused. The generated executor remains the source of all other state updates.

The local cases are:

- `JMP` and the eight conditional jumps;
- `CALL` and the eight conditional calls;
- `RET` and the eight conditional returns;
- the eight `RST` opcodes and undocumented `RSTV`;
- `PCHL`;
- undocumented `JX5` and `JNX5`.

This intentionally duplicates a small part of the architectural decode. Any
future change to control-flow semantics in the generated executor must update
the local resolver and its differential tests together.

## Validation

The candidate passes:

- 16/16 m8085 smoke tests;
- 62/62 ISA and undocumented-instruction comparison tests;
- all five benchmark programs with the same per-program cycles: 1,596, 226,
  182, 382, and 343 (2,729 total).

Commands used:

```sh
make test-m8085 test-m8085-compare bench-m8085
scripts/synth/run_nextpnr.sh ecp5 m8085 1 100
scripts/synth/run_nextpnr.sh ice40 m8085 1 100
scripts/synth/run_vivado_remote.sh m8085 2.8 xck26-sfvc784-2LV-c
scripts/synth/run_radiant_remote.sh m8085 4.0 noretime core
```

Seeds 1 through 3 were used for the reported ECP5 mean and seeds 1 through 5
for the UP5K mean. Vivado periods 3.0, 2.8, and 2.6 ns were tried; 2.8 ns gave
the best achieved result (2.685 ns, 372.439 MHz). The Radiant result uses the
same non-retimed configuration as the baseline.

The baseline RTL hash is `550e25568cea29ad17f8868f80b478abdfe18be9`; the
candidate RTL hash is `d33ca1d6364b6b4923038e838a41249ea9773560`.

## Scope

This is a timing optimization, not a compatibility fix. The existing m8085
interrupt, conventional combinational `IN`, odd-stack-address, and prefetched
self-modifying-code gaps remain. See `doc/COMPATIBILITY_GAPS.md` before treating
the core as a complete instruction-compatible replacement.
