# DOT-180 on an FPGA

Status: **simulated and sized, never run on a board.** No board has been bought. Branch `fpga/prep`, based on pull request #8. The files in `rtl/` are not changed.

## What differs from the silicon version
| Part | Silicon | FPGA | Why |
|---|---|---|---|
| clock gates | latch cell | the FPGA's own gated clock buffer | ordinary logic must not gate a global clock |
| core clock gate | behind the free clock | parallel to it, same edges | an FPGA has no tree that balances two gates in a row. `scripts/fpga_crg.py` makes this file from `rtl/crg_cdc_unit.v` by one replacement |
| SRAM, boot ROM | macro, logic | block memory, same behaviour | saves logic |
| SPI flash | external chip | small read-only flash made of block memory | first test needs no extra hardware |
| pads, SRAM timing, power, analogue | real | **not tested by an FPGA** | see below |

## Checked so far
| Check | Result |
|---|---|
| Original full-chip test suite on the FPGA cells | 20 of 20 seeds, `reports/fpga_seeds.log` |
| Demo program on the FPGA top: boot, self-check, echo, sleep, clock change, reset, memory self-test | PASS, `reports/fpga_sim.log` |
| Place and route, Lattice ECP5 (slowest speed grade 6) | routes, 64 to 75 MHz over the seeds tried, 50 needed |
| Place and route, AMD Artix-7 XC7A35T-1 (slowest grade), free tools, no Vivado | 7 of 8 seeds route. All 7 meet 50 MHz: 59 to 70 MHz. Seed 1 does not route. `reports/fpga_artix7.log` |
| Loadable file for that chip | made, 2.19 MB, **with placeholder pins, not for any board** |
| Demo program on the Artix-7 netlist after synthesis | PASS, `reports/fpga_artix7_gates.log`. Result of the last memory test is not visible there |
| Artix-7 timing in Vivado (AMD's own check) | **NOT RUN** |
| Place and route, Gowin GW2AR-18 | **FAILED** in the free tool: 26 clock gate buffers wanted, 24 exist |
| Hold time between the gated clocks on an FPGA | **NOT CHECKED.** Neither free tool analyses it. Vivado does |
| Real board | NOT RUN |

## Artix-7 without Vivado
Yosys, nextpnr-xilinx and prjxray (the openXC7 tools) replace Vivado. Everything runs on Linux; nothing has to be installed on the laptop.

**The tool's own speed report was too good.** It said 80 MHz. Reading its source showed why: it leaves block memories, registered multipliers and writes into small memories out of the check, and it gives every flip-flop 0.1 ns. `fpga/nextpnr_xilinx_timing.patch` adds these delays from AMD's data sheet DS181 v1.27.1, speed grade -1, using the largest value where one number stands for several. With them the same design gives 59 to 70 MHz. Only these numbers count.

Still weaker than Vivado: no hold check, wire delays come from measurements by the prjxray project and not from AMD, no check of clock paths that run through logic, input and output pins not timed.

Tools used: openXC7/nextpnr-xilinx bc9b234, openXC7/prjxray, chip file for xc7a35tftg256-1. To set up: clone nextpnr-xilinx with its submodule `xilinx/external/prjxray-db`, apply the patch, `cmake -DARCH=xilinx -DBUILD_GUI=OFF -DBUILD_PYTHON=OFF`, `make`; then `pypy3 xilinx/python/bbaexport.py --device xc7a35tftg256-1 --bba x.bba` and `bbasm --l x.bba xc7a35tftg256.bin`; build `xc7frames2bit` in prjxray; Python packages textx, intervaltree, pyyaml, ordered-set, parse, pyjson5, simplejson, numpy.

## What it needs (complete chip with 32 KiB SRAM, boot ROM and boot flash)
| Family | Logic (LUT) | Flip-flops | Block RAM | Multipliers | Source |
|---|---|---|---|---|---|
| Artix-7 XC7A35T | about 4,350 of 20,800 (21 %) | 2,492 of 41,600 (6 %) | 12 of 50 (24 %) | 4 of 90 | Yosys synthesis |
| ECP5 25F | 7,202 of 24,288 (29 %) | 2,625 of 24,288 (11 %) | 24 of 56 (43 %) | 4 of 28 | after routing |
| ECP5 85F | 7,202 of 83,640 (9 %) | 2,625 of 83,640 (3 %) | 24 of 208 (12 %) | 4 of 156 | after routing |

## What an FPGA run can and cannot prove
Can: logic on real clocks, boot, firmware, interrupts, serial and SPI and I2C with real parts, hours of running instead of milliseconds of simulation.
Cannot: speed of the silicon, SRAM macro, pads, clock gate cells, power, yield, anything about the SCL process.

## Commands
    make fpga-sim                      # simulate the FPGA top with the demo program
    bash scripts/fpga_size.sh          # sizes for three families
    make fpga-artix7                   # Artix-7: netlist, 4 routing seeds, verdict, file (about 7 minutes)
    make fpga-artix7-gates             # demo program on the Artix-7 netlist (about 10 minutes)
    nextpnr-ecp5 --25k --package CABGA381 --speed 6 --json build/fp/ulx3s.json --lpf fpga/ulx3s.lpf --textcfg out.config --freq 50

## Next steps
1. Choose a board. 2. Write its pin file and clock block from the vendor's own files. 3. Run `make fpga-artix7` again with the real pins (`XDC=file`). 4. Hold time: one Vivado run if possible. Without it, a hold fault would show only on the board and could not be cured by a slower clock. 5. Board tests: demo program, then 24 hours of self-test loops.
Prices and the board comparison: `docs/FPGA_BOARDS.md`.
