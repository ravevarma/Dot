# Decisions and assumptions
| # | Decision | Why | Risk | How checked | What would change it |
|---|---|---|---|---|---|
| 1 | CPU: own `dot180_cpu` (from Dot-1), not PicoRV32 | standard traps and precise bus errors; PicoRV32 has a private IRQ scheme and no bus error input | young core | 64 official tests, random programs against an independent model, full-chip runs | a shuttle rule that demands a proven core |
| 2 | RV32IM, no C and no A | only what is built and tested is claimed | code is larger | illegal-instruction tests | code size over 28 KB |
| 3 | Register blocks accept 32-bit access only | fewer corner cases | byte writes in drivers trap | sweep of all 12288 words | a driver that needs bytes |
| 4 | clk_aon from a pin | no oscillator IP | one more part on the board | lost-clock and ratio tests | approved oscillator IP |
| 5 | No PLL | optional in the brief | limited to pin speed | - | approved PLL |
| 6 | Pads, SRAM and clock cells are functional models in their own files | no licensed views | real cells may behave differently | contract text in each file | SCL kit |
| 7 | Public GF180MCU used for a study at 5 V | open and the same node class | not SCL | labelled everywhere | SCL kit |
| 8 | Shuttle IX is closed (Silicon Number requests until 24 Sep 2026, final GDS 16 Nov 2026) | official page read on 28 Dec 2026 | next call unknown | c2s.gov.in | a new call |
| 9 | Interrupt priority is a registered tree, address decode has its own clock, register write is delayed one clock | the 180 nm study showed 33 ns and 40 ns paths | one more clock per access | timing study, all tests rerun | faster library |
