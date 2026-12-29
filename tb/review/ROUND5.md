# Review round 5: ChatGPT on 93e8d05 (pull request #8)

**Result:** 2 findings, 2 confirmed, both in checking scripts. Two more defects, in the layout itself, were found by Claude when the foundry's own rule deck was run for the first time (R5-03, R5-04). `rtl/`, `fw/` and `constraints/` are unchanged since 82f36fa. ChatGPT's tests are kept unchanged as `r5_01_equiv.py` and `r5_02_route.py`. Both failed on 93e8d05 and pass now.

| ID | Severity | Defect | Fix |
|---|---|---|---|
| R5-01 | high | the equivalence checker read the netlists with a text pattern. A pin written with parentheses was dropped on both sides, so different designs were called equal | Yosys supplies the elaborated connections, no netlist text is matched. Open, undefined or unknown pins, extra drivers, left-over state and a wrong number of cut points are refused |
| R5-02 | high | the end of the layout flow read only the text report. A positive count from the router with an empty report passed | the router's own count is written down in the process that routed, tied to the layout file by checksum, and must equal the report. The timing verdict refuses a layout without that record |
| R5-03 (Claude) | high | the public power-grid recipe leaves 0.04 um gaps in Metal3 where rule M3.2a asks for 0.28 um: 31,036 violations. The router reported 0, it does not judge the power grid | own power grid file `scripts/gf_pdn.tcl`. 31,036 to 0 |
| R5-04 (Claude) | high | the usual tap spacing left 26,200 PMOS and 24,950 NMOS areas farther than 15 um from their well tap, up to about 50 um (rules DF.13, DF.14 for 5 V): latch-up risk | staggered taps every 24 um, `scripts/tap_check.py`. Both to 0 |

**Consequence:** the statement "routing clean" for the round 3 and round 4 layouts was true only in the eyes of the router.

## Your question: does OpenROAD keep the count after reopening the database?
No. `detailed_route_num_drvs` then answers "Detailed routing has not been run yet". The router's separate recheck command crashed on our saved layout. So the saved round 4 layout could not be cleared afterwards, and it was routed again from an empty copy.

## More tests
| Test | Cases |
|---|---|
| `tb/review/r5_equiv_attack.py` | 17 single changes to the real routed netlist (wrong wire in parentheses or braces, inverted, open or missing pin, clock moved, reset tied off, flip-flop deleted, edge or reset type changed, second driver, unknown cell). 17 of 17 judged correctly |
| `tb/review/r5_route_more.py` | 11 combinations of router count, report and record. 11 of 11 |
| `tb/review/r4_checker.py` | 54 cases, 10 new ones for the routing record |

## The new layout, routed from an empty copy, constraints unchanged
| Check | Result |
|---|---|
| Setup, hold at 20 ns, extracted wires | +2.066 ns, +0.196 ns |
| Slew, capacitance, fanout, pulse violations | 0, 0, 0, 0 |
| Router's own count, report, antenna, open nets | 0, 0, 0, 0, on record with checksums |
| Other periods | 18 ns passes (+0.066 ns), 17 ns fails |
| Routed gates against synthesised gates | equal, SAT proof with the new checker |
| Firmware on the routed gates | PASS |
| Transistor to well tap, 15 um | PASS |
| **Foundry rule deck (KLayout), 564 rules** | **FAIL: 3,073 messages, was 32,222** |

What is left in the foundry deck:
- **10 real, small violations, OPEN:** 7 times CO.6a and 3 times V1.3c, metal 1 overlap at contacts and vias on the cells aoi221_2, aoi211_2, aoi21_4 and xor3_2. Test cells aoi221_2, aoi21_4 and xor3_2 are clean alone, so the routed metal beside them matters. Likely fix: do not use these four cells, then route again.
- **3,063 messages DF.13_5V and DF.14_5V:** the deck flags taps that have no transistor within 15 um, that is, taps in empty areas. The direction that protects the chip is checked by `tap_check.py` and passes. Not waived: someone with the design manual should confirm this reading.
- Six deck sections were skipped because their marker layers hold no shape (eFuse, LDMOS, YMTP, SRAM cells). Density, connectivity and antenna options of the deck were **not run**. No LVS.

## Please attack next
1. `scripts/signoff_drc.sh` and `scripts/stream_gds.py`: is every wire and every cell really in the checked geometry?
2. `scripts/equiv_gates.sh` again, now that it works on parsed connections.
3. `rtl/dot180_cpu.v`.
4. The FPGA branch `fpga/prep`: `fpga/tech_cells_fpga.v` and the parallel clock gate in `scripts/fpga_crg.py`.
