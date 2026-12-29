# DOT-180 specification, version 2.0 candidate

A 32-bit RISC-V controller with a small INT8 dot-product unit. It exists to try reusable DOT parts in cheap 180 nm silicon.
It is **not** the DOT 11 laptop chip and does not run Linux (see appendix A).

## 1. Block diagram

```
 clk_ref ─┐                                   ┌───────────────── clk_core (stops in sleep) ──────────────────┐
 clk_alt ─┤ glitch-free ─ divider ─ clk_free ─┤ CPU RV32IM ─┐                                                 │
          └─ switch        (skips)            │             ├─ bus fabric ─┬─ boot ROM 8 KB                   │
 clk_aon ── lost-clock detector, watchdog,    │ DMA ────────┘  2 masters   ├─ SRAM 32 KB (4 banks) ─ MBIST    │
            reset and cause (own domain)      └──────────────  14 slaves ──┴─ 12 register blocks ────────────┘
 tck ────── JTAG TAP (own domain)                             clk_free: dot4 CRG PMU INTC UART SPI I2C GPIO TIMER WDT(regs) DMA(regs, clk_core) DIAG
```
Editable drawing: `block_diagram.svg`. Pads: 26 signals (`soc_top.v`). Supply pads are not counted because the I/O library is unknown.

## 2. CPU
| Item | Frozen choice |
|---|---|
| ISA | RV32IM_Zicsr, little endian, `-march=rv32im_zicsr_zifencei -mabi=ilp32 -mstrict-align` |
| Not present | C, A, F, PMP, debug module, triggers. AMO and compressed opcodes are illegal instructions |
| Privilege | machine and user |
| Reset vector | `0x00000000` |
| Traps | standard `mepc/mcause/mtval/mret`. Causes 0,1,2,3,4,5,6,7,8,11. Misaligned access traps before the bus is touched |
| Interrupts | 11 external (from INTC), 7 timer. `mtvec` direct or vectored |
| Counters | `mcycle` and `minstret` are true 64-bit counters: both halves change in the same clock. A write to one half replaces that clock's count, an instruction that writes `minstret` does not count itself. Software must still read high, low, high |
| Bus faults | precise: fetch 1, load 5, store 7 |
| Speed | 10.5 clocks per instruction measured in the self-test, about 4.7 million instructions/s at 50 MHz. No cache |

The prompt preferred RV32IMC. C is **not** claimed because it is not built. Cost: larger code. See `DECISIONS.md`.

## 3. Memory map (byte addresses, ends inclusive)
| Base | End | Resource | CPU | DMA | Sizes |
|---|---|---|---|---|---|
| 0x00000000 | 0x00001FFF | boot ROM | read, execute | read | 1, 2, 4 bytes |
| 0x00010000 | 0x00017FFF | SRAM | read, write, execute | read, write | 1, 2, 4 bytes |
| 0x10000000 + n × 0x1000 | + 0xFFF, n = 0 to 11 | DOT, CRG, PMU, INTC, UART, SPI, I2C, GPIO, TIMER, WDT, DMA, DIAG | read, write | none | 4 bytes only |

Everything else, every register hole and every wrong direction gives a bus error with **no side effect**. Full bit list: `02_REGISTERS.md`.
Old names 0x10000010/14/18 are translated to GPIO.OUT, UART.TXDATA and UART.TX_READY, so there is one copy of the state.

## 4. Bus fabric
Registered Wishbone B4 Classic style. Request → choose → check → issue → access → reply.
| Rule | Value |
|---|---|
| Arbitration | round robin. With both masters asking, ownership alternates |
| Fastest access | 6 clocks from request to reply (measured), an illegal address is refused in 6 or less |
| Timeout | 64 strobe clocks. ACK in clock 64 still counts, ACK beats timeout |
| After a timeout | error to the master, slave **quarantined**: refused at once until its late answer is swallowed or DIAG.QUAR is cleared by software. Clearing by software while an answer is still under way is software's risk |
| Writes | sent to the slave once. The fabric never repeats one. After a timeout the write may or may not have happened |
| Worst wait | bounded, proved for any slave behaviour (`formal/fv_bus.v`, proof uses a 5-clock timeout) |

## 5. DMA
One channel, whole words, addresses count up. ROM or SRAM to SRAM only. Length 4 to 32768 bytes. Checked **before** the first transfer: alignment, range,
wrap-around, and upward overlap (destination inside the source). Downward overlap is allowed. Control word: START alone or ABORT alone. START while busy, or both bits together, is refused as a whole: bus error, nothing changes, a running transfer continues. ABORT stops after the current word. A bus error stops it at once with a code.

## 6. Clocks, reset, sleep
| Clock | Source | Limits |
|---|---|---|
| clk_ref, clk_alt | pins | 50 MHz target each, unrelated phase. clk_alt is the place for an approved PLL later |
| clk_aon | pin | slower than clk_free / 8. Tested 0.67 to 1.25 MHz |
| tck | pin | 10 MHz in the constraints |

- Source switch: a branch opens only after the other reports closed, on its own falling edge. A gap, never a short pulse.
- Lost clock: clk_aon asks the system clock to echo a bit. 12 silent ticks → reset, forced return to clk_ref, cause LOST. If clk_ref itself is dead the chip stays in reset.
- Reset: asserts without a clock, releases in step with each domain's clock. Length at least 8 clk_aon ticks for **every** cause, however short the `por_n` pulse is. Causes POR, WDT, LOST, SW are kept in the always-on part. **clk_aon must run, otherwise the chip stays in reset.**
- Shortest legal `por_n` pulse: set by the flip-flop reset width of the final library. The external supervisor must respect it.
- Brown-out: there is **no** on-chip detector. An external supervisor must pull `por_n` low.
- Sleep: clk_core stops when PMU.SLEEP_EN is set, the CPU waits in WFI and bus, DMA and MBIST are idle. An interrupt that is pending **and** enabled in `mie` restarts it, which is exactly the condition that ends WFI, or any PMU.WAKE_MASK source. A pending but disabled interrupt neither wakes the clock nor prevents sleep. Software that enables nothing and masks nothing sleeps until the watchdog or a reset. SRAM keeps its contents because power stays on. There is no power gating.

Clock crossings: single bits through `tech_sync2`; the watchdog settings as a frozen bundle with a request/acknowledge bit; reset causes change only while the reader is in reset; JTAG start as a 4-phase request, held until the core clock has ticked.

**Watchdog rule for firmware:** counted from the clk_aon edge that starts or restarts the count, the warning comes at edge LOAD/2 (rounded down), the timeout at edge LOAD, the reset one edge later. LOAD 0 acts as 1, LOAD 0 or 1 gives no warning. The crossing into clk_aon adds 2 to 4 ticks before the count starts. In the self-test the handler finishes 620 clocks after the warning (measured) and the main program needs several hundred more, so with 50 MHz and a 1 MHz clk_aon use LOAD ≥ 100. Our own test broke this rule at 60 and was reset (bug D07).

## 7. Boot
1. On power-on: dot4 self-check, GPIO = 0x12, UART prints `K`.
2. Warm reset with an intact program in SRAM (checksum): prints `W` and restarts it.
3. Else load image A from SPI flash address 0 (`A`), if damaged image B at 0x10000 (`B`), if both are damaged print `E`, set SCRATCH0 = 0xBADB0071 and stop.

Image: `DOT1`, length, two 32-bit sums, code. Length is checked before SRAM is written. The sums find accidents, **not attackers. There is no secure boot.**
ROM service: a machine-mode jump to `0x10` runs the memory self-test and never returns. The ROM first switches off interrupts and the caller's trap handler. A running watchdog is not stopped.

## 8. Test features
| Feature | State |
|---|---|
| JTAG TAP | 4-bit IR: IDCODE 0x1 (`0x1D180001`, manufacturer field 0 = none assigned), BYPASS 0xF, STATUS 0x8, MBIST 0x9 |
| MBIST | March C− with two backgrounds, all 32 KB. Needs a key, and through JTAG also the `test_en` pin. **Erases SRAM.** A JTAG start wakes a sleeping core clock. After a reset an old, unfinished request is acknowledged but not run. Writes whole words only, so byte-write strobes are not tested. 393,216 clocks = 7.9 ms at 50 MHz (calculated) |
| Scan | only RTL hooks: `scan_mode` selects clk_ref, opens clock gates and gives resets to the pin. **No scan chains are inserted** |
| Boundary scan, CPU debug | none |

## 9. Performance, measured in RTL simulation
| Task | Clocks | At 50 MHz |
|---|---|---|
| 256-element INT8 dot product, plain C loop | 32,346 | 647 µs |
| same, unrolled by 4 | 23,733 | 475 µs |
| same, dot4 unit | 8,967 | 179 µs |

3.6 times faster than the loop, 2.6 times faster than the unrolled loop. The bus, not the multiplier, is the limit now. Energy: not measured, not estimated for SCL.

## 10. Area and speed: what is known
| Item | Value | Kind |
|---|---|---|
| Logic without SRAM, public GF180MCU 9-track 5 V cells | 0.81 mm², 22,336 cells, 3,750 flip-flops | synthesis |
| same after routing (round 5 layout) | 0.89 mm² of cells in a 1.35 × 1.35 mm block | layout study |
| Speed of that layout, extracted wires | 50 MHz met: setup +2.07 ns, hold +0.20 ns, no electrical violations. 18 ns also passes, 17 ns fails. 10 small foundry-rule violations open | public GF180 layout study, SRAM timing is an assumed budget, **not SCL** |
| 75 and 100 MHz, before clock tree | miss by 1.1 and 4.5 ns | placement estimate |
| 32 KB SRAM | **unknown**, no macro available | open |
| SCL area, speed, power | **unknown**, no kit available | open |

GF180 numbers say the logic is reasonable for the node. They must not be converted into SCL numbers. 16/32/64 KB cannot be compared until macro areas exist; the design uses four identical 8 KB banks so 16 KB is a small change.
Official shuttle limits found on 28 Dec 2026: die 2×2, 3×3, 4×4 or 5×5 mm including seal ring, at most 100 pins, bond pad pitch at least 90 µm. 26 signals plus supplies fit even the 2×2 mm pad count (13 pads per side with 400 µm corners = 52); SRAM area will decide the size.

## 11. Floorplan strategy (plan only)
SRAM banks in two pairs on one side, pins facing a shared channel, halo on all sides; CPU and fabric next to them; clock unit near the clock pads and away from the SRAM edge; 65 to 70 % cell utilisation only if congestion allows; power ring and stripes calculated from the kit's current limits. Widths, pad counts, taps, fill, seal ring: from the licensed kit, not guessed here.

## Appendix A. DOT 11 laptop targets: where they stand
| Target (RevB) | On this chip |
|---|---|
| 2P + 2E RV64 cores, 2.4/1.6 GHz, L1/L2/L3 14.375 MiB | excluded. One RV32 core, no cache |
| Integrated GPU, ISP, DSP, codec, UFS, eDP, USB-C, Wi-Fi 7, Bluetooth 6 | excluded |
| 16 GB LPDDR5X | excluded. 32 KB SRAM |
| NPU / tensor engine | reduced to 4 INT8 multipliers. No TOPS claim |
| Always-on RV32 control, wake, watchdog | **reused idea**: this chip tests that class of block |
| DMA, bus errors, quarantine, clock and reset unit | **reused idea** |
| Security processor | excluded |
| 3 W typical, 4 W ceiling including RAM, 60 s window; 40 Wh battery; copper cooling; 110×40 mm board; 30×30 mm package | future goals, nothing measured. RevB page 3 says "3 W sustained", the prompt says "3 W typical": one wording must be chosen |

A Linux computer can test this chip over UART or SPI flash. Linux itself does not run on it.
