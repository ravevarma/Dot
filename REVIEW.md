# How people and AI reviewers work on DOT-180

One design, one editor at a time. Reviewers report problems. A problem counts only when a test shows it.

## For a reviewer (ChatGPT, a person, anyone)
Read `docs/01_SPECIFICATION.md` first, then the RTL. Best places to look, most risky first:

1. `rtl/crg_cdc_unit.v`: clock switch, lost clock, reset release, watchdog crossing
2. `rtl/bus_interconnect.v`: timeout, quarantine, permissions
3. `rtl/dot180_cpu.v`: traps, CSR rules, delayed register write
4. `rtl/dma.v`, `rtl/sram_wrapper.v`, `rtl/peripherals.v`
5. `constraints/functional.sdc`: anything that hides a real timing path
6. `docs/`: claims that the evidence in `reports/` does not support

Report each finding like this:

    ID:        R1-01                (round 1, finding 1)
    File:      rtl/dma.v line 42    (commit hash)
    Claim:     what is wrong, in one sentence
    Trigger:   exact register writes or signal sequence that shows it
    Expected:  value or behaviour, with the specification section
    Got:       wrong value or behaviour
    Certainty: sure / probable / guess

Please do not send rewritten files, style opinions, or features outside the specification. "I found nothing in this file" is a useful answer.

## What happens to a finding
1. A test is written that fails if the claim is true.
2. It fails: confirmed. The design is fixed, the test stays for ever, `docs/bug_triage.csv` gets a row.
3. It passes: rejected, with the test as the reason. The reviewer may answer once with a better trigger.
4. After a fix: `make smoke`, `make regression formal cdc mutants` must pass again.

## When a round ends
After two rounds in a row without a confirmed design bug, more talking adds little. The next step is then real hardware (FPGA), not another round.
**No number of review rounds makes this chip ready for fabrication.** That needs the items in `docs/FOUNDRY_BLOCKERS.md`: a licensed kit, real memory and pads, foundry checks, a shuttle slot and human engineers who sign.

## Round log
| Round | Reviewer | Commit | Findings | Confirmed | Rejected |
|---|---|---|---|---|---|
| 1 | ChatGPT | 13bb997 | 2 | 2 (R1-01, R1-02) | 0 |
| 2 | ChatGPT | b478463 | 5 | 5 (R2-01 to R2-05) | 0 |
| 3 | Claude (author, **not independent**) | a386169 | 7 | 7 (R3-01 to R3-07), see `tb/review/ROUND3.md` | - |
| 4 | ChatGPT | 82f36fa | 3 | 3 (R4-01 to R4-03), plus R4-04 found while fixing, see `tb/review/ROUND4.md` | 0 |
| 5 | ChatGPT | 93e8d05 | 2 | 2 (R5-01, R5-02), plus R5-03 to R5-05 found while fixing, see `tb/review/ROUND5.md` | 0 |
| 5b | Claude, finishing R5-05, not an independent round | 6cf3a14 | 0 new in the design | R5-05 closed, see `tb/review/ROUND5B.md` | 0 |
| 6 | open, ChatGPT | newest commit of pull request #8 | - | - | - |

Rounds in a row without a confirmed bug: **0 of 2**. Only independent rounds count.

Reviewer tests that confirmed a bug are kept unchanged in `tb/review/` and run in every `make blocks`.
Also mentioned in round 1: software can clear a quarantine bit while the late answer is still on its way. That is written in the specification, section 4, as software's risk, so it is not counted as a finding. A trigger that causes harm **without** software clearing the bit would be.
