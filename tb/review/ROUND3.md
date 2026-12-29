# Review round 3, on commit a386169

**Who:** Claude, the author of the design. This is a self-review, so it does NOT count as an independent round. ChatGPT must verify it.
**Result:** 7 defects: 4 in the RTL, 1 in the boot ROM, 1 in the constraints, 1 in the layout flow. Each was shown failing before the fix and passing after it. **The withdrawn 50 MHz claim (R3-07) is the most important line on this page.** Manufacturing stays on HOLD.

| ID | Severity | Defect | Test | Fix |
|---|---|---|---|---|
| R3-01 | high | A JTAG self-test started while the CPU sleeps was lost, because the start was one pulse into a stopped clock. STATUS then still showed DONE without FAIL from an older run: a broken memory looks good | `tb_R3_01` | start is held until the core clock ticks, and it wakes that clock |
| R3-02 | medium | If the probe stops TCK right after the scan, the request bit stays set. Any later warm reset (with test_en high) started the self-test again and erased SRAM | `tb_R3_02` | the first 3 clocks after reset only acknowledge |
| R3-03 | medium | UART receive at DIV 4 (legal minimum) sampled at 75 to 100 % of the bit. A sender 0.5 % fast: 67 of 400 bytes wrong, 1 % fast: 132 of 400 | `tb_R3_03` | sample point moved to the middle; DIV 4 to 20 checked at +/-2 % |
| R3-04 | low | Writing one half of the timer in the clock where the low half wraps changed the other half too: time could be 2^32 ticks wrong | `tb_R3_04`, proof `fv_timer` | a write replaces the whole tick |
| R3-05 | low | ROM self-test service at 0x10 kept the caller's interrupts and trap handler, which live in the SRAM it erases: the chip hung without a result | `tb_R3_05` | ROM switches both off first |
| R3-06 | high for sign-off | Timing constraints tied the SRAM pins to the clock at the chip pin. The clock reaches the registers about 8.5 ns later. Read slack was overstated by that delay, writes were understated, and 1,030 useless hold buffers were added | `scripts/sdc_check.py` | SRAM budgets use clocks defined at the SRAM clock pins |
| R3-07 | high for sign-off | The layout flow printed "post-route" timing, but OpenROAD kept its placement estimates and silently ignored the extracted wires | read the saved layout in a new process: `make postroute-sta` | timing is read in a new process, and a missed limit now fails the run |

**R3-06 and R3-07 withdraw an earlier claim of ours.** The first layout (13bb997) was reported as +0.24 ns at 50 MHz. Read correctly it is **-3.60 ns**.
The new layout is **-3.75 ns at 20 ns**. Setup and hold pass at 24 ns (about 41 MHz), with 80 small slew or capacitance violations still open. So 50 MHz is NOT met in the GF180 study.
**Superseded by `ROUND4.md`:** that layout also had one open net (R4-04). The layout made after round 4 meets 50 MHz.
That layout was placed and routed with the first version of the R3-06 fix. The final version (`-combinational`) was used to read its timing.

## Run it
    bash tb/review/run_round3.sh .                    # fixed design: everything passes
    bash tb/review/run_round3.sh /old/checkout --reproduce   # a386169: controls pass, all five triggers fail with their own message
    make synth sdc-check                              # R3-06. Old file: git show a386169:constraints/functional.sdc > /tmp/old.sdc; python3 scripts/sdc_check.py /tmp/old.sdc

## Attacked without finding a defect
| Area | How |
|---|---|
| JTAG TAP | `tb_tap`: independent model, random TMS/TDI, pauses, status |
| SRAM, DMA, MBIST together | `tb_memmix`: shadow memory, 10 different seeds; MBIST finds 12 of 12 planted faults of 6 types per seed |
| I2C on the wires | `tb_i2c`: slow edges, stretching, 6 dividers, unordered START/STOP detector |
| Boot ROM | `bootfuzz.py`: 57 flash images, including the largest legal one |
| Scan hooks | `tb_scan`: 2000 random states |
| Watchdog bundle delay | `sdc_check.py`: 1.9 ns needed, 500 ns allowed. The file asked for this check, but no script had ever run it |

## Known limits, not counted as defects
- MBIST writes whole words only. A fault in a single byte-write strobe that appears only in byte writes is not found.
- IRQ 8 (MBIST) has no clear bit. It stays pending until the next self-test starts, so a handler must disable it in INTC.
- A JTAG self-test request that arrives in the first clocks after a reset is dropped. STATUS then shows neither BUSY nor DONE: send it again.

## Please attack next
1. Are the six fixes right, and did they break anything? Especially `jtag_tap.v` (start, arm) and `pmu` (wake by test).
2. The new constraints: is anything hidden by `set_false_path -hold` on the synchronised inputs or by the generated clocks?
3. The new benches themselves. Three of my bench errors were found on the way (repeated seeds, an I2C model that repeated a byte, a checker that could not fail).
4. The 50 MHz gap: placement uses wire values about 30 % below the extracted worst case, so it stops optimising too early.
5. CPU: this round did not re-examine `dot180_cpu.v`.
