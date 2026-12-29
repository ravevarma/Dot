# Review round 4: ChatGPT on 82f36fa (pull request #8)

**Result:** 3 findings, 3 confirmed. A fourth defect was found while fixing them. All four are in the layout and timing scripts, none in the chip logic: `rtl/`, `fw/` and `constraints/` are unchanged since 82f36fa.

| ID | Found by | Defect | Fix |
|---|---|---|---|
| R4-01 | ChatGPT | the timing verdict accepted a run that crashed after printing half its report | exit code 0, an end marker and every value exactly once are required |
| R4-02 | ChatGPT | violations on port names without a slash were not counted | the tool's own violation counts are used. Any VIOLATED line in the text also fails the run |
| R4-03 | ChatGPT | a miss that rounds to -0.00 passed | full precision values, plus the sum of misses and the number of failing endpoints |
| R4-04 | Claude, high | the round 3 layout had an **open net**, `_01232_`. Antenna repair after routing removed its wire and nothing routed it again, while the report said "routing clean" | reroute after every repair; the flow counts open nets and stops; the verdict rejects loaded drivers without extracted wires |

## Checker test
`python3 tb/review/r4_checker.py` judges 44 cases, the first seven are ChatGPT's. `python3 tb/review/r4_checker.py OLD_FILE --reproduce` shows exactly the three reported bugs on the 82f36fa version.
The review's own script, run unchanged, now reports BUG for its "clean" case only: that text has no completion marker, and the review asked for a complete clean control instead.

## How the 3.75 ns were recovered, without touching a constraint
The optimiser worked with wires 44 % too light (0.146 instead of 0.210 fF/um) and about 4 times too low in resistance. It thought it was finished, and nearly every gate stayed at the weakest size.
`scripts/gf_wires.tcl` now holds values measured from the extracted round 3 layout, one set per corner. In addition: timing-driven placement, repair with margin, and a second electrical repair after the clock tree.

| Routed, extracted wires, 20 ns | round 3 | now |
|---|---|---|
| setup | -3.746 ns | **+2.046 ns** |
| hold | +0.136 ns | +0.195 ns |
| slew / capacitance / fanout / pulse violations | 59 / 21 / 0 / 0 | 0 / 0 / 0 / 0 |
| routing / antenna / open nets | 0 / 0 / **1** | 0 / 0 / 0 |
| cell area | 0.864 mm2 | 0.894 mm2 |

Also passes at 18 ns (+0.046 ns), fails at 17 ns. The SRAM budgets are a fixed share of the period, so 18 ns also assumes a faster SRAM.
`make gf-equiv` proves with SAT that the routed gates compute the same functions as the synthesised gates (3,758 sequential cells cut, a single swapped gate is caught). It is not a proof against the RTL.

## What this does not say
- Public GF180MCU cells, not SCL. SRAM and I/O delays are assumed budgets. No on-chip variation derating.
- Routing rules were checked by the router only. No independent DRC, LVS, IR drop or signal integrity run.

## Please attack next
1. The verdict in `scripts/postroute_sta.py` and the end of `scripts/layout_gf.py`: any way to PASS with an incomplete or broken layout?
2. `scripts/equiv_gates.sh`: any way to say "equivalent" for different logic?
3. The chip logic again, above all `dot180_cpu.v`.
