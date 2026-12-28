# Boot ROM entry. The table at 0x10 is a stable interface for loaded programs.
.section .reset,"ax"
.globl _start
_start: j reset
.balign 16
        j rom_mbist              # 0x10: test all SRAM, never returns
.balign 4
rom_trap:                        # any trap while in ROM: report and stop. No SRAM needed.
    csrr t0, mcause
    li   t1, 0xBAD10000
    or   t0, t0, t1
    li   t1, 0x1000B000
    sw   t0, 0(t1)
1:  wfi
    j 1b
reset:
    la   t0, rom_trap
    csrw mtvec, t0
    li   sp, 0x17FE0
    j    rom_main
rom_mbist:                       # registers only: SRAM is about to be erased
    csrw mie, zero               # the caller's interrupts and trap handler live in SRAM: switch both off (R3-05)
    la   t0, rom_trap
    csrw mtvec, t0
    li   s0, 0x1000B000
    li   t0, 0xB157
    sw   t0, 0x14(s0)
1:  lw   t0, 0x18(s0)
    andi t1, t0, 2
    beqz t1, 1b
    andi t0, t0, 4
    li   t1, 0x600D0000
    lw   t2, 4(s0)               # SCRATCH1: number of tests already passed
    add  t1, t1, t2
    beqz t0, 2f
    li   t1, 0xBAD000FF
2:  sw   t1, 0(s0)
3:  wfi
    j 3b
