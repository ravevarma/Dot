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
| Place and route, AMD Artix-7 | **NOT RUN.** Needs AMD Vivado, which is not available here |
| Place and route, Gowin GW2AR-18 | **FAILED** in the free tool: 26 clock gate buffers wanted, 24 exist |
| Hold time between the gated clocks on an FPGA | **NOT CHECKED.** The free ECP5 tool does not analyse it. Vivado does |
| Real board | NOT RUN |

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
    nextpnr-ecp5 --25k --package CABGA381 --speed 6 --json build/fp/ulx3s.json --lpf fpga/ulx3s.lpf --textcfg out.config --freq 50

## Next steps
1. Choose a board. 2. Write its pin file and clock block from the vendor's own files. 3. Vivado timing at 50 MHz, setup and hold, before any money is spent. 4. Board tests: demo program, then 24 hours of self-test loops.
Prices and the board comparison: `docs/FPGA_BOARDS.md`.
