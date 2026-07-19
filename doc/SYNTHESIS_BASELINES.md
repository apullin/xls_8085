# Routed synthesis baselines

These are the first fresh multi-target measurements of RTL commit `df71d91`,
collected on 2026-07-19. The benchmark-cycle totals are i8085 4,102, n8085
3,405, and m8085 2,729. Effective throughput is therefore routed Fmax divided
by that core's cycle total.

| Routed target | i8085 MHz | n8085 MHz | m8085 MHz | n/i throughput | m/i throughput |
|---|---:|---:|---:|---:|---:|
| iCE40 UP5K, nextpnr seed 1 | 24.457 | 18.371 | 21.199 | 0.905x | 1.303x |
| ECP5 25k, nextpnr seed 1 | 77.190 | 62.516 | 73.180 | 0.976x | 1.425x |
| Nexus LIFCL-40, Radiant | 139.198 | 84.983 | 93.032 | 0.735x | 1.005x |
| Kria K26, Vivado | 401.445 | 277.008 | 290.276 | 0.831x | 1.087x |

The ranking is not target-independent. m8085 is a clear throughput win on
UP5K and ECP5, nearly ties i8085 on Nexus, and retains only an 8.7% projected
win on K26 because the older i8085 combinational structure maps very well to
the K26 LUT6/carry fabric. n8085 ranges from a small loss on ECP5 to a much
larger loss on Nexus and K26.

## Area

| Target metric | i8085 | n8085 | m8085 |
|---|---:|---:|---:|
| UP5K logic cells | 2,125 | 2,818 | 2,811 |
| ECP5 TRELLIS_COMB / FF | 2,473 / 237 | 3,157 / 423 | 3,433 / 465 |
| Nexus LUT4 / registers | 1,745 / 243 | 2,030 / 375 | 2,270 / 462 |
| K26 CLB LUT / registers | 1,237 / 200 | 1,269 / 374 | 1,412 / 435 |

## Method details

- nextpnr used explicit aggressive targets (50 MHz UP5K, 100 MHz ECP5),
  `--timing-allow-fail`, and seed 1. A five-seed UP5K m8085 sample ranged from
  20.50 to 21.77 MHz, so small changes require seed sweeps.
- Vivado 2025.2.1 ran out of context on `xck26-sfvc784-2LV-c`. Each core was
  swept near its useful timing constraint: 2.5 ns i8085, 3.7 ns n8085, and
  3.5 ns m8085. Looser single runs materially understated the available Fmax.
- Radiant 2026.1 used `LIFCL-40-7BG400I`, industrial performance grade 7,
  path-based placement with three iterations, and no Synplify retiming. All
  runs were signoff hold-clean. The artificial debug XOR was false-pathed.
- All wrappers use the no-interrupt benchmark profile. This is a like-for-like
  core comparison, not full-feature dynamic-input area characterization.

K26 reports warn that `HD.CLK_SRC` is unset in the out-of-context design. Nexus
reports also show a 200 MHz minimum-pulse-width limit for the automatically
selected external clock pin. The table intentionally reports core register
data-path Fmax; a deployable system still needs real clocking, memory, I/O, and
board constraints.

## Retiming experiment

Aggressive Synplify retiming on Nexus changed i/n/m Fmax to 142.227, 82.672,
and 104.286 MHz. That makes m8085 1.102x i8085 in projected throughput, but its
register count grows from 462 to 1,064. Those numbers are provisional until
post-synthesis simulation or sequential equivalence validates the transformed
netlists.
