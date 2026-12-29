# Round 5b (author, not an independent round): the open layout finding R5-05 is closed

Asked for: finish R5-05. Design files, firmware, constraints and proofs are unchanged. **Manufacturing: HOLD.**

## What was done
1. **10 real metal errors.** aoi221_2, aoi211_2, aoi21_4 and xor3_2 were used 15 times in the whole chip. Synthesis no longer sees them (and stops if one appears), layout may not insert them. Synthesised and routed again.
2. **More than 3,000 tap messages.** The deck flags a tap with no transistor within 15 um. Those taps sat in the empty part of the core. Nothing was waived: `scripts/idle_taps.py` removes them and ordinary filler takes their place. 1,682 of 7,916 went, 403 of them row-end cells. The dangerous direction, a transistor without a tap, is still checked on the finished mask, and every N-well still has a tap. The netlists before and after differ only in tap and filler cells.

## Result
| Check | Round 5 | Now |
|---|---|---|
| Foundry rule deck, 564 rules | 3,073 | **0** (3,324 after step 1, all tap messages) |
| Setup, hold at 20 ns | +2.066, +0.196 ns | +1.771, +0.195 ns |
| 18 ns | passed by 0.066 ns | **fails by 0.229 ns** |
| Slew, capacitance, fanout, pulse, router, antenna, open nets | 0 | 0 |
| Routed gates equal synthesised gates; 17 attacks on that checker | PASS | PASS |
| Firmware on synthesised and on routed gates | PASS | PASS |
| Transistor to tap 15 um | PASS | PASS |

The price: about 0.3 ns less speed margin.

## Found on the way
ChatGPT's test `r5_02_route.py` (unchanged) failed with the first version of the tap step, which assumed that every layout has taps and that the script runs from the repository folder. Fixed in `layout_gf.py`. The fake tool in my own `r5_route_more.py` got one more answer.

## Not done
LVS; density, connectivity and antenna options of the deck; RTL against gates; simulation with delays; scan insertion; any SCL work. The layout has no SRAM macro and no pads. It was not made in one uninterrupted run, see the top of `reports/gf180_layout.txt`. 100 chip seeds and mutants were last run in round 4, on the same design files.

## Please attack next
1. `scripts/idle_taps.py`: may row-end cells be removed? They also stretched the wells 2.5 um past the row. The deck accepts it; is there a reason it should not?
2. `scripts/signoff_drc.sh` and `scripts/stream_gds.py`: is every shape really in the checked mask?
3. Branch `fpga/prep`: `fpga/nextpnr_xilinx_timing.patch` and `tb/xc7_models.v`.
