# DOT-180 round 2 | b47846366731096a2d0a77172e21d1817b41ad51

R1-01 and R1-02 verified with tb/review/R1.sv. The old 13bb997 CRG failed with a 209 ns reset and watchdog events at ticks 51 and 101. The revised reset lasted approximately 9.53 microseconds at the tested phase. LOAD 100 warned at 50 and expired at 100. Reset asserted on tick 101 as specified. tb/tb_reset.sv passed 1,235 checks. See GitHub issues #1 through #5 for the individual reproducers. These were focused Icarus 12 simulations. I did not re-run all 100 seeds or physical timing.

Five reproducible observations follow for maintainer triage. Prioritize 01 and 03. The DMA command precedence and counter sample semantics need explicit decisions. No RTL changes.

~~~
ID:        R2-01
File:      rtl/bus_interconnect.v lines 84, 101 (b478463)
Claim:     A second timeout overrides a simultaneous quarantine release for a different slave.
Trigger:   CPU reads 0x10000. Keep SRAM silent for 64 strobe cycles. Read ROM at 0 and leave it silent. Pulse only SRAM ACK on ROM cycle 64. Never assert q_clr. Retry SRAM at 0x10004.
Expected:  Section 4 and DIAG.QUAR require the late ACK to release SRAM. QUAR=1 for ROM only. Retry should issue.
Got:       QUAR=3. The retry is rejected without a strobe. Moving the ACK to cycle 63 gives QUAR=1 and successful retry. Synthetic delays at the fabric boundary.
Certainty: sure

ID:        R2-02
File:      rtl/dma.v lines 10, 24, 42 (b478463)
Claim:     A CTRL write rejected for START while busy can still abort the active transfer.
Trigger:   Set mtvec=0x40 to a loop. DMA at 0x1000A000 with SRC=0, DST=0x10000, LEN=128. Write CTRL=1, execute li x2,3 and sw x2,12(x1) with x1=0x1000A000. Control uses x2=1.
Expected:  Section 5 and DMA.CTRL specify a busy START error. If the failed write is rejected as a unit, DMA should finish 128 bytes. START and ABORT precedence on an error is unspecified.
Got:       Both stores trap with mcause=7, mtval=0x1000A00C. CTRL=3 stops after 8 bytes with CODE=6. CTRL=1 allows 128 bytes and DONE.
Certainty: probable

ID:        R2-03
File:      rtl/soc_core.v line 33 and rtl/peripherals.v lines 200, 205 (b478463)
Claim:     The PMU reports a disabled timer interrupt as an enabled CPU wake.
Trigger:   Set PMU.CTRL=1, leave WAKE_MASK=0, write TIMER.CMP_LO=16 then CMP_HI=0. Write mie=0, execute WFI and wait for compare. Control uses mie=0x80.
Expected:  Section 6 and PMU.WAKE_STAT bit 0 require an enabled interrupt for CPU_IRQ attribution. With MTIE clear, CPU_IRQ should remain 0.
Got:       Eight clocks after compare, core_en=1, CPU_IRQ=1, SLEEP_CNT=1 but CPU still in WFI. With MTIE set, WFI exits. The PMU receives raw irq_t OR irq_e.
Certainty: sure

ID:        R2-04
File:      rtl/dot180_cpu.v lines 33, 258, 359–360 (b478463)
Claim:     Writing minstret suppresses the external retire pulse for a completed instruction.
Trigger:   Run csrrwi zero,minstret,5 followed by addi x2,zero,7. Count retire pulses through the fetch at PC=8. Control substitutes mscratch.
Expected:  Section 2 CPU and the retire port contract at line 33 specify one pulse per finished instruction. Two pulses, x2=7, minstret=6.
Got:       One pulse, x2=7 and minstret=6. Control gives two pulses. The failure concerns the port, not the architectural count. c_ret has no functional consumer in this SoC.
Certainty: sure

ID:        R2-05
File:      rtl/dot180_cpu.v lines 172, 232, 265–266 (b478463)
Claim:     A high-half cycle read can sample the old upper word for one clock after the low half wraps.
Trigger:   Run li x1,-7, csrw mcycle,x1, csrr x2,mcycleh with the supplied ROM latency. Seven clock increments separate the write and the decode sample. Compare independent runs using mcycle instead, or initializing with -6.
Expected:  Section 2 CSR support and lines 154, 232, 264–266 imply a coherent 64-bit count at the decode sample. 0xFFFFFFF9 + 7 = 0x100000000, so high=1.
Got:       x2=0. The matching low-half run returns 0. Starting at -6 gives high=1. The carry is pending at the tested sampling point. Exact architectural read timing is not independently specified.
Certainty: probable
~~~

## Reproduction

Use a clean checkout of the named revision and Icarus Verilog 12 with Bash and GNU timeout. From tb/review run

    bash run_round2.sh /path/to/Dot --reproduce

The command succeeds only when all six controls pass and each trigger fails at its own named assertion. To check a subsequent fix run

    bash run_round2.sh /path/to/Dot

The second mode expects all triggers and controls to pass. It returns nonzero if any issue remains. The tests use read-only hierarchical observations of internal signals. R2-01 uses synthetic slaves. R2-02 through R2-05 instantiate soc_core with the production ROM timing and small directed programs in place of the firmware. No internal RTL state is forced. Review the test assumptions if internal names or latencies change.

The early software-clear risk from round 1 is excluded. R2-01 never clears any bit in software. No conclusions about silicon speed or fabrication readiness follow from these simulations.
