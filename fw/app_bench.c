/* app_bench.c : the same 256-element signed INT8 dot product in software and on the dot4 unit, same CPU, same memory. */
#include "dot180.h"
typedef unsigned u32; typedef signed char s8; volatile u32 tn, t_n; extern u32 jump_ret; const volatile u32 seed_word __attribute__((section(".rodata.seed"))) = 0x5EED0001;
u32 on_trap(u32 c, u32 pc, u32 v) { (void)v; DIAG_SCRATCH0 = 0xBADE0000 | c; return pc; }
static union { u32 w[64]; s8 b[256]; } x, y;
__attribute__((noinline)) int dot_sw(const s8 *a, const s8 *b, int n) { int s = 0; for (int i = 0; i < n; i++) s += a[i] * b[i]; return s; }
__attribute__((noinline)) int dot_sw_unrolled(const s8 *a, const s8 *b, int n) { int s = 0; for (int i = 0; i < n; i += 4) s += a[i]*b[i] + a[i+1]*b[i+1] + a[i+2]*b[i+2] + a[i+3]*b[i+3]; return s; }
/* the unit needs 3 clocks and a bus access takes longer, so no polling is needed between B and RESULT */
__attribute__((noinline)) int dot_hw(const u32 *a, const u32 *b, int n) { int s = 0; for (int i = 0; i < n; i++) { DOT_A = a[i]; DOT_B = b[i]; s += (int)DOT_RESULT; } return s; }
static u32 cyc(void) { u32 c; __asm__ volatile("csrr %0, mcycle" : "=r"(c)); return c; }
int main(void) { u32 r = seed_word; for (int i = 0; i < 64; i++) { r = r * 1664525 + 1013904223; x.w[i] = r; r = r * 1664525 + 1013904223; y.w[i] = r; }
    u32 t0 = cyc(); int s = dot_sw(x.b, y.b, 256); u32 t1 = cyc(); int u = dot_sw_unrolled(x.b, y.b, 256); u32 t2 = cyc(); int h = dot_hw(x.w, y.w, 64); u32 t3 = cyc();
    if (s != h || s != u) { DIAG_SCRATCH0 = 0xBAD00001; for (;;) ; }
    DIAG_SCRATCH1 = t1 - t0; DIAG_SCRATCH1 = t2 - t1; DIAG_SCRATCH1 = t3 - t2; DIAG_SCRATCH0 = 0x600D0001; for (;;) ; }
