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
| G11 | Netlist equivalence proof | equal | PARTIAL: routed gates equal synthesised gates (SAT). RTL against gates NOT RUN | `reports/gf_equiv.log` | run LEC from the RTL |
| G12 | Public GF180 layout study | 50 MHz, clean rules | **FAIL, close:** setup +2.07 ns, hold +0.20 ns, router clean, but the foundry rule deck still finds 10 small metal violations and 3,063 tap messages to be judged | `reports/gf180_layout.txt`, `reports/foundry_drc.log` | exclude four cells, route again; LVS and density not run |
| G20 | Independent review | two rounds in a row without a confirmed bug | 0 of 2. Round 1: 2, round 2: 5, round 3 (self-review): 7, round 4: 3 plus 1, round 5: 2 plus 3, one open (R5-05) | `REVIEW.md` | round 6 by ChatGPT |
| G13 | Gate simulation with delays | pass | NOT RUN | - | after final layout |
| G14 | FPGA on a board | runs | NOT RUN. Simulated and sized only | `docs/FPGA.md` | Vivado timing, then buy a board |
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

Highest defensible level: an RTL candidate under review, with a public-library layout study. Not tapeout-ready.
