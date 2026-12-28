# Release gates, 28 December 2026
Approval owner for every row: **[APPLICANT to name a human]**. An automated run approves nothing.

| ID | Check | Needed | Result | Evidence | Left to do |
|---|---|---|---|---|---|
| G01 | Old bench reproduced | same output | PASS | `reports/bench_audit.log` | - |
| G02 | Lint in 3 tools | clean | PASS | `make lint` | - |
| G03 | Block tests | all pass | PASS | `reports/blocks.log` | - |
| G04 | CPU tests | claimed features pass | PASS | `reports/isa.log` | longer random runs |
| G05 | Whole chip, 100 seeds | 100 | PASS | `reports/seeds_100.log` | more seeds, FPGA hours |
| G06 | Clock, reset, latch audit | no unexplained item | PASS | `reports/cdc.log` | commercial CDC tool |
| G07 | Proofs | proved, not vacuous | PASS | `reports/formal.log` | more blocks |
| G08 | Mutants | 6 of 6 | PASS | `reports/mutants.csv` | - |
| G09 | Rebuild from export | identical, all pass | PASS | `reports/release_rebuild.log` | - |
| G10 | Functional coverage bins | all hit or justified | NOT RUN | - | build the model |
| G11 | Netlist equivalence proof | equal | NOT RUN | firmware on gates passes | run LEC |
| G12 | Public GF180 layout study | 50 MHz, clean routing | OUT OF DATE: passed for commit 13bb997 | `reports/gf180_layout.txt` | repeat for the current RTL; does not count for SCL |
| G20 | Independent review | two rounds in a row without a confirmed bug | round 1: 2 bugs, round 2: 5 bugs, all fixed | `REVIEW.md` | round 3 |
| G13 | Gate simulation with delays | pass | NOT RUN | - | after final layout |
| G14 | FPGA on a board | runs | NOT RUN | - | choose board, write clock cells |
| G15 | Scan, ATPG | coverage target | NOT RUN | hooks only | needs cells |
| G16 | SCL mapping, timing | all corners | BLOCKED | `make place` | kit |
| G17 | DRC, LVS, antenna, density, IR, EM, ESD | clean | BLOCKED | `make drc` | kit |
| G18 | Shuttle slot, Silicon Number, forms | assigned | BLOCKED | `FOUNDRY_BLOCKERS.md` | next call |
| G19 | Human review | signed | NOT RUN | - | reviewers |

## Status
| Item | Status |
|---|---|
| Proposal | DRAFT, applicant fields and quotations open |
| Portable RTL | PASS in simulation with the gaps above |
| FPGA | NOT RUN |
| SCL mapping | BLOCKED |
| Physical verification | BLOCKED |
| Manufacturing release | **HOLD** |

Highest defensible level: a verified RTL candidate with a public-library layout study. Not tapeout-ready.
