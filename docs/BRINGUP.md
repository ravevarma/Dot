# First-silicon bring-up order (plan)
Limits for voltage and current come from the approved board and kit, not from this file. Stop at the first unexpected result.
1. Resistance between supplies, unpowered. 2. Core and I/O supply with current limit, `por_n` low, clocks off: note leakage. 3. clk_ref and clk_aon on, release `por_n`: current rises.
4. JTAG IDCODE `0x1D180001`. 5. `test_en` high, MBIST by JTAG: DONE without FAIL. 6. UART 115200 8N1: `K`, then `E` with an empty flash. GPIO low nibble shows 2.
7. Program flash, expect `KA?`, answer `R` to the question mark; GPIO 0-3 wired to 4-7 and an I2C memory at 0x50 are needed for the full self-test. 8. Peripheral loopbacks, DMA, dot4.
9. clk_alt switch, stop clk_alt: cause LOST. 10. Watchdog. 11. Speed, voltage and temperature sweep within approved limits. 12. Power: idle, sleep, dot4 loop. 13. Write errata.
