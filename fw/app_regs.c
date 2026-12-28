/* app_regs.c : visits every one of the 12288 register words, reading and writing.
   Existing registers: reset value, direction, and for plain RW registers all bits. Holes: must trap. */
#include "dot180.h"
#include "regs_table.h"
typedef unsigned u32; volatile u32 tn, t_n; extern u32 jump_ret; const volatile u32 seed_word __attribute__((section(".rodata.seed"))) = 0x5EED0001;
u32 on_trap(u32 cause, u32 pc, u32 val) { (void)val; if (cause != 5 && cause != 7) { DIAG_SCRATCH0 = 0xBADE0000 | cause; for (;;) ; } tn++; return pc + 4; }
static void fail(u32 a, u32 k) { DIAG_SCRATCH1 = a; DIAG_SCRATCH0 = 0xBAD70000 | k; for (;;) ; }
#define N (sizeof regs / sizeof regs[0])
int main(void) {
    u32 nx = 0, hits = 0, holes = 0, bits = 0;
    for (u32 i = 0; i < N; i++) if (regs[i].rd && !regs[i].live) { u32 v = REG(regs[i].a); if (v != regs[i].reset) fail(regs[i].a, 1); }
    for (u32 a = 0x10000000; a < 0x1000C000; a += 4) {
        int hit = nx < N && regs[nx].a == a; u32 i = hit ? nx++ : 0; int rd = hit && regs[i].rd, wr = hit && regs[i].wr; if (hit) hits++; else holes++;   /* table is in address order */
        tn = 0; (void)REG(a); if (tn != (rd ? 0 : 1)) fail(a, 2); if (!wr) { tn = 0; REG(a) = 0; if (tn != 1) fail(a, 3); }
        /* sub-word writes are refused everywhere and change nothing */
        if (rd && !regs[i].live) { u32 v = REG(a); tn = 0; *(volatile unsigned char *)a = 0x5a; *(volatile unsigned short *)a = 0x5a5a; if (tn != 2 || REG(a) != v) fail(a, 4); }
    }
    static const u32 rw[] = {0x10001000+0xC, 0x10002004, 0x10003004, 0x10003008, 0x1000300C, 0x10004010, 0x1000600C, 0x10006010, 0x1000700C, 0x10007010, 0x10008008, 0x1000800C, 0x10008010, 0x1000A000, 0x1000A004, 0x1000A008, 0x1000B000 + 4};
    for (u32 k = 0; k < sizeof rw / 4; k++) for (u32 i = 0; i < N; i++) if (regs[i].a == rw[k]) for (u32 b = 0; b < 34; b++) { u32 v = b < 32 ? 1u << b : b == 32 ? ~0u : 0; REG(rw[k]) = v; if (REG(rw[k]) != (v & regs[i].mask)) fail(rw[k], 5); bits++; }
    if (hits != N || hits + holes != 12288 || !seed_word) fail(0, 6);
    REG(0x10001000 + 0xC) = 0; DIAG_SCRATCH1 = hits + (bits << 12); DIAG_SCRATCH0 = 0x600D0000 | hits; for (;;) ;
}
