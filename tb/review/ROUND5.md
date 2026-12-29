# Review round 5: ChatGPT on 93e8d05 (pull request #8)

**Result:** 2 findings, 2 confirmed, both in checking scripts. `rtl/`, `fw/` and `constraints/` are unchanged since 82f36fa. ChatGPT's tests are kept unchanged as `r5_01_equiv.py` and `r5_02_route.py`. Both failed on 93e8d05 and pass now.

| ID | Severity | Defect | Fix |
|---|---|---|---|
| R5-01 | high | the equivalence checker read the netlists with a text pattern. A pin written with parentheses was dropped on both sides, so different designs were called equal | Yosys supplies the elaborated connections, no netlist text is matched. Open, undefined or unknown pins, extra drivers, left-over state and a wrong number of cut points are refused |
| R5-02 | high | the end of the layout flow read only the text report. A positive count from the router with an empty report passed | the router's own count is written down in the process that routed, tied to the layout file by checksum, and must equal the report. The timing verdict refuses a layout without that record |

## Your question: does OpenROAD keep the count after reopening the database?
No. `detailed_route_num_drvs` then answers "Detailed routing has not been run yet". The router's separate recheck command crashed on our saved layout. So the saved round 4 layout could not be cleared afterwards, and it was routed again from an empty copy.

## More tests
| Test | Cases |
|---|---|
| `tb/review/r5_equiv_attack.py` | 17 single changes to the real routed netlist (wrong wire in parentheses or braces, inverted, open or missing pin, clock moved, reset tied off, flip-flop deleted, edge or reset type changed, second driver, unknown cell). 17 of 17 judged correctly |
| `tb/review/r5_route_more.py` | 11 combinations of router count, report and record. 11 of 11 |
| `tb/review/r4_checker.py` | 54 cases, 10 new ones for the routing record |

@@RESULTS@@

## Please attack next
1. `scripts/signoff_drc.sh` and `scripts/stream_gds.py`: is every wire and every cell really in the checked geometry?
2. `scripts/equiv_gates.sh` again, now that it works on parsed connections.
3. `rtl/dot180_cpu.v`.
4. The FPGA branch `fpga/prep`: `fpga/tech_cells_fpga.v` and the parallel clock gate in `scripts/fpga_crg.py`.
