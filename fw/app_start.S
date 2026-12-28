.section .reset,"ax"
.globl _start
_start: la t0, trap
    csrw mtvec, t0
    la t0, _bss
    la t1, _ebss
1:  bgeu t0, t1, 2f
    sw zero, 0(t0)
    addi t0, t0, 4
    j 1b
2:  call main
3:  j 3b
.balign 4
.globl trap
trap: addi sp, sp, -64
    sw ra,0(sp); sw t0,4(sp); sw t1,8(sp); sw t2,12(sp); sw a0,16(sp); sw a1,20(sp); sw a2,24(sp); sw a3,28(sp)
    sw a4,32(sp); sw a5,36(sp); sw a6,40(sp); sw a7,44(sp); sw t3,48(sp); sw t4,52(sp); sw t5,56(sp); sw t6,60(sp)
    csrr a0, mcause
    csrr a1, mepc
    csrr a2, mtval
    call on_trap
    csrw mepc, a0
    lw ra,0(sp); lw t0,4(sp); lw t1,8(sp); lw t2,12(sp); lw a0,16(sp); lw a1,20(sp); lw a2,24(sp); lw a3,28(sp)
    lw a4,32(sp); lw a5,36(sp); lw a6,40(sp); lw a7,44(sp); lw t3,48(sp); lw t4,52(sp); lw t5,56(sp); lw t6,60(sp)
    addi sp, sp, 64
    mret
.globl jump_to                   # call an address that must fault. The handler returns to our caller.
jump_to: mv t0, ra
    la t1, jump_ret
    sw t0, 0(t1)
    jr a0
.globl user_probe                # drop to user mode, try two CSR reads, come back with ecall. Result bits: 0 mscratch trapped, 5 cycle trapped
user_probe: addi sp, sp, -16
    sw ra, 0(sp)
    li t0, 0x1888                # clear MPP (user) and interrupt enables
    csrc mstatus, t0
    la t0, 1f
    csrw mepc, t0
    mret
1:  la t1, t_n
    sw zero, 0(t1)
    csrr t2, mscratch            # must trap in user mode
    lw a0, 0(t1)
    sw zero, 0(t1)
    csrr t2, cycle               # traps unless mcounteren allows it
    lw t3, 0(t1)
    slli t3, t3, 5
    or a0, a0, t3
    ecall                        # the handler makes us machine again
    lw ra, 0(sp)
    addi sp, sp, 16
    ret
.section .bss
.globl jump_ret
jump_ret: .space 4
