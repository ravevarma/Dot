# Verification report

Everything below ran on 28 December 2026 with open tools on the files in this package. "PASS" means the check ran and its result was read, not just exit code 0. No list of tests proves that a chip has no bugs.

| Check | Command | Result | Evidence |
|---|---|---|---|
| Lint, 3 tools | `make lint` | PASS | - |
| Peripherals, JTAG, clock unit, bus | `make blocks` | PASS, 1345 peripheral checks | `reports/blocks.log` |
| Reset length and watchdog edges, swept | `make blocks` | PASS, 1235 checks | `reports/blocks.log` |
| Reviewer test from round 1 | `make review` | PASS (failed before the fix) | `tb/review/R1.sv` |
| 64-bit counters compared every clock near the wrap | `make blocks` | PASS, 12 seeds of 300,000 clocks | `reports/blocks.log` |
| Reviewer tests from round 2 | `make review` | PASS (all five failed before the fixes) | `tb/review/ROUND2.md` |
| Round 3 tests | `make review` | PASS (all five failed before the fixes) | `tb/review/ROUND3.md` |
| JTAG against a model, I2C on the wires, scan hooks | `make blocks` | PASS | `reports/blocks.log` |
| CPU, DMA and self-test sharing the SRAM | `make special` | PASS, 10 seeds, 12 of 12 planted memory faults each | `reports/memmix.log` |
| Boot ROM, 57 good and damaged images | `make special` | PASS | `reports/bootfuzz.log` |
| Constraints against the netlist | `make sdc-check` | PASS (failed before the fix) | `reports/sdc_check.log` |
| Bus, random, 2 masters, slow, silent and late slaves | `tb_bus` seeds 1 to 5 | PASS, 60,000 accesses: about 26,000 accepted, 32,600 refused as specified, 1,330 timed out or quarantined | `reports/bus.log` |
| CPU, official tests | `make isa` | 64 pass, 3 fail, all 3 for features not claimed: `ma_data` (hardware misaligned access), `breakpoint` (triggers), `pmpaddr` (PMP) | `reports/isa.log` |
| CPU, random programs against mini-rv32ima | `make isa` | 60 of 60 equal, about 600 instructions each | `reports/isa.log` |
| Whole chip, 172 self-checks, random clocks, phases, jitter | `make regression` | 100 of 100 seeds | `reports/seeds_100.log` |
| All 12,288 register addresses | `make special` | PASS | `reports/special.log` |
| Damaged boot images, planted SRAM fault | `make special` | PASS | `reports/special.log` |
| Clock, reset and latch structure | `make cdc` | PASS, 35 synchronisers, 17 bundle bits accepted for a written reason | `reports/cdc.log` |
| Unbounded proofs | `make formal` | 4 of 4, each also refutes a planted false claim | `reports/formal.log` |
| Deliberate faults | `make mutants` | 6 of 6 caught by every intended checker, clean control passes | `reports/mutants.csv`, fault lab |
| Firmware on mapped gates, and again on the gates of the routed layout (GF180, no delays) | `make gatesim` | PASS, PASS | `reports/gates.log`, `gates_final.log` |
| Place and route study, public GF180, 50 MHz: timing | `make gf-layout` | PASS: setup +1.771 ns, hold +0.195 ns, 0 electrical, router, antenna or open-net errors | `reports/gf180_layout.txt` |
| The same layout: foundry rule deck | `make gf-drc` | PASS: 564 rules, 0 violations. Six sections skipped (no such devices). Density, connectivity and antenna options NOT RUN | `reports/foundry_drc.log` |
| The same layout: well taps | `make gf-drc` | PASS | `reports/tap_check.log` |
| Routed gates against synthesised gates | `make gf-equiv` | PASS, SAT proof | `reports/gf_equiv.log` |
| Timing verdict itself | `make review` | PASS, 54 cases | `tb/review/r4_checker.py` |
| Everything above except mutants, gates and layout, from the exported archive in an empty folder | see README | PASS, 100 of 100 seeds | `reports/release_rebuild.log` |

## Deliberate faults
| ID | Caught by |
|---|---|
| F01 bundle not frozen | structure audit, skew scoreboard |
| F02 plain clock selector | structure audit, pulse monitor |
| F03 no answer for unmapped address | latency check. The 64-clock timeout still rescued the bus after 67 clocks, reported separately |
| F04 missing default | latch audit, lint, random bus test |
| F05 reset released without clock | structure audit, warm-reset sweep (only after the bench was improved, bug D06) |
| F06 broad false path | loss of timed paths against the reference constraints |

## What failed on the way
Three rounds of the 100-seed run were needed: 95, then 94, then 100. The first two logs are kept. All causes were in the tests, and each was confirmed by numbers before changing anything (`bug_triage.csv`, D07 and D08). Real design bugs: D01 to D05.

## Review round 1
ChatGPT found two real errors that all 100 chip runs, the proofs and the mutants had missed. Reason: no test compared reset length or watchdog edges with the numbers in the specification. The self-test only asked whether they happened.
After the fixes every check was repeated except the layout. The quick timing estimate before the clock tree fell from +0.38 to +0.02 ns, so the layout must be repeated before anyone quotes 50 MHz for this version.

## Review round 2
Five findings, all confirmed on b478463 with the reviewer's own tests. R2-05 was created by our own speed-up D04. R2-01 escaped the first bus proof because no property said that a late answer must always end a quarantine; that property now exists and finds the old bug. The two open questions of the reviewer were decided: a refused DMA control word has no effect at all, and both counter halves must agree in every clock.
Quick timing estimate before the clock tree at 50 MHz: +0.09 ns. The layout has not been repeated.

## Review round 3 (self-review by Claude, not independent)
Seven defects, listed in `tb/review/ROUND3.md`. The worst was in our own evidence: the first layout never met 50 MHz. Its timing came from estimates, because the tool ignored the extracted wires.
**Every earlier sentence that says 50 MHz was met after routing is withdrawn.** The archive rebuild in the table above was made before the reviews and has not been repeated; a clean copy of the round 3 commit passed smoke, cdc and formal.

## Review round 4
Three findings by ChatGPT, all confirmed, all in the timing verdict. While fixing them we found that the round 3 layout had one open net. Details and the way the speed was recovered: `tb/review/ROUND4.md`.

## Review round 5
Two findings by ChatGPT, both confirmed, both in checking scripts. The foundry's public rule deck was run for the first time and found real layout defects the router cannot see. Details: `tb/review/ROUND5.md`.

## Round 5b
The layout finding of round 5 is closed: the foundry's public rule deck now finds 0 violations. Details: `tb/review/ROUND5B.md`.

## Not covered
- Real metastability, analog behaviour, gate delays: simulation cannot show them. No MTBF figure is given because the library data is missing.
- Scan: only the clock and reset hooks are simulated. There are no chains and no patterns.
- Proof uses a 5-clock timeout instead of 64 to stay small. The 64-clock edge is tested by simulation at 63, 64 and 65.
- Proofs assume masters hold their request until answered.
- Second oracle: register reset values come from the same source as the RTL. About 60 addresses and values are also written by hand in `app.c` and `tb_bus.sv`.
- DMA abort was tested once per run, sleep entry with DMA running only through its interlock.
- Line coverage was used to find gaps. There is no formal functional coverage model with bins; that is open work.
- I2C: single master, 7-bit addresses, no arbitration. SPI: 8 bits, one chip select. UART: 8N1 only.
