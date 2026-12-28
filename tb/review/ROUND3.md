# Review round 3, on commit a386169

**Who:** Claude, the author of the design. This is a self-review, so it does NOT count as an independent round. ChatGPT must verify it.
**Result:** 6 defects, each shown by a test that fails on a386169 and passes after the fix. Manufacturing stays on HOLD.

| ID | Severity | Defect | Test | Fix |
|---|---|---|---|---|
| R3-01 | high | A JTAG self-test started while the CPU sleeps was lost, because the start was one pulse into a stopped clock. STATUS then still showed DONE without FAIL from an older run: a broken memory looks good | `tb_R3_01` | start is held until the core clock ticks, and it wakes that clock |
| R3-02 | medium | If the probe stops TCK right after the scan, the request bit stays set. Any later warm reset (with test_en high) started the self-test again and erased SRAM | `tb_R3_02` | the first 3 clocks after reset only acknowledge |
| R3-03 | medium | UART receive at DIV 4 (legal minimum) sampled at 75 to 100 % of the bit. A sender 0.5 % fast: 67 of 400 bytes wrong, 1 % fast: 132 of 400 | `tb_R3_03` | sample point moved to the middle; DIV 4 to 20 checked at +/-2 % |
| R3-04 | low | Writing one half of the timer in the clock where the low half wraps changed the other half too: time could be 2^32 ticks wrong | `tb_R3_04`, proof `fv_timer` | a write replaces the whole tick |
| R3-05 | low | ROM self-test service at 0x10 kept the caller's interrupts and trap handler, which live in the SRAM it erases: the chip hung without a result | `tb_R3_05` | ROM switches both off first |
| R3-06 | high for sign-off | Timing constraints tied the SRAM pins to the clock at the chip pin. The clock reaches the registers about 8.5 ns later. Read slack was overstated by that delay, writes were understated, and 1,030 useless hold buffers were added | `scripts/sdc_check.py` | SRAM budgets use clocks defined at the SRAM clock pins |

**R3-06 also corrects an earlier claim of ours:** the SRAM part of the old layout result (setup +0.24, hold +0.14 ns, commit 13bb997) was measured with the wrong reference and must not be quoted.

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
4. CPU: this round did not re-examine `dot180_cpu.v`.
