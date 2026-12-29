/* app_fpga.c : first program for a real board. Needs only the serial port (115200 baud, 8N1) and LEDs.
   Prints what it measured, then answers keys:  other keys are echoed, 'm' memory self-test (erases the program, press reset after it),
   'r' software reset, 'c' change to the second clock and back, 'z' sleep until the next timer interrupt. */
#include "dot180.h"
typedef unsigned u32; typedef signed char s8;
const volatile u32 seed_word __attribute__((section(".rodata.seed"))) = 0x5EED0001; extern u32 jump_ret; volatile u32 tn, t_n; static volatile u32 ticks, bad;
static void put(int c) { while (!(UART_TX_READY & 1)) ; UART_TXDATA = c; }
static void str(const char *s) { while (*s) { if (*s == '\n') put('\r'); put(*s++); } }
static void hex(u32 v) { for (int i = 28; i >= 0; i -= 4) put("0123456789ABCDEF"[v >> i & 15]); }
static void res(const char *n, int ok) { str(n); str(ok ? " ok\n" : " FAIL\n"); if (!ok) bad++; }
static u32 cyc(void) { u32 c; __asm__ volatile("csrr %0, mcycle" : "=r"(c)); return c; }
static void next(u32 us) { TIMER_CMP_HI = 0xFFFFFFFF; TIMER_CMP_LO = TIMER_TIME_LO + us; TIMER_CMP_HI = 0; }
u32 on_trap(u32 c, u32 pc, u32 v) { (void)v; if (c == 0x80000007) { ticks++; GPIO_OUT = ticks; next(200000); return pc; }
    str("trap "); hex(c); str(" at "); hex(pc); str("\n"); bad++; return pc + 4; }
int main(void) { static u32 a[64], b[64]; u32 r = seed_word, t; int s = 0; GPIO_OE = 0xFF; GPIO_OUT = 0x81;
    str("\n\nDOT-180 on FPGA. id "); hex(CRG_ID); str(" reset cause "); hex(CRG_RST_CAUSE); str("\n");
    for (int i = 0; i < 64; i++) { r = r * 1664525 + 1013904223; a[i] = r; }
    DMA_SRC = (u32)a; DMA_DST = (u32)b; DMA_LEN = 256; DMA_CTRL = 1; while (DMA_STATUS & 1) ;
    for (int i = 0; i < 64; i++) s |= a[i] ^ b[i];
    res("dma copy", !s && (DMA_STATUS & 2)); DMA_STATUS = 6;
    int sw = 0; for (int i = 0; i < 4; i++) sw += ((s8 *)a)[i] * ((s8 *)b)[i]; DOT_A = a[0]; DOT_B = b[0]; res("dot4 unit", (int)DOT_RESULT == sw);
    res("multiply and divide", a[1] / 7 * 7 + a[1] % 7 == a[1]);
    t = TIMER_TIME_LO; u32 c = cyc(); while (TIMER_TIME_LO - t < 10000) ; c = cyc() - c; str("clocks in 10 ms "); hex(c); str("\n"); res("clock is 50 MHz", c > 495000 && c < 505000);
    TIMER_TIME_HI = 0; TIMER_TIME_LO = 0; next(200000); __asm__ volatile("csrw mie, %0; csrsi mstatus, 8" :: "r"(128));
    str(bad ? "SELF-CHECK FAILED\n" : "SELF-CHECK PASSED\n"); DIAG_SCRATCH0 = bad ? 0xBAD00001 : 0x600D0001; str("keys: m r c z, others echo\n");
    for (;;) { u32 k = UART_RXDATA; if (k >> 31) continue; k &= 255;
        if (k == 'r') { str("reset\n"); while (!(UART_STATUS & 2)) ; CRG_SW_RST = 0x5AFE; for (;;) ; }
        else if (k == 'c') { u32 o = CRG_CLK_REQ ^ 1; str("clock change\n"); for (t = cyc(); cyc() - t < 100000;) ; CRG_CLK_REQ = o; while (!(CRG_CLK_STAT & 4)) ; UART_DIV = o ? 401 : 434; TIMER_PRESC = o ? 45 : 49; str("on clock "); put('0' + (int)o); str("\n"); }
        else if (k == 'z') { u32 n = ticks; PMU_CTRL = 1; while (ticks == n) __asm__ volatile("wfi"); PMU_CTRL = 0; str("slept and woke, sleeps "); hex(PMU_SLEEP_CNT); str("\n"); }
        else if (k == 'm') { str("memory test\n"); for (t = cyc(); cyc() - t < 100000;) ; ((void (*)(void))0x10)(); }
        else put((int)k); } }
