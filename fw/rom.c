/* rom.c : boot ROM. 1) legacy smoke test  2) warm restart if the program in SRAM is still intact
   3) load image A from SPI flash, else image B  4) report an error and stop.
   Image: "DOT1" magic, length in bytes, sum A, sum B (Fletcher style over words), then the code.
   The check finds accidents, not attackers. There is no secure boot on this chip. */
#include "dot180.h"
typedef unsigned u32;
#define MAGIC 0x31544F44u
#define BOX ((volatile u32 *)0x17FE0)      /* [0] warm marker [1] length [2] [3] sums */
#define WARM 0x5741524Du
static void put(int c) { while (!(UART_TX_READY & 1)) ; UART_TXDATA = c; }
static u32 spi(u32 v) { SPI_TXDATA = v; while (SPI_STATUS & 1) ; return SPI_RXDATA; }
static u32 word(void) { u32 w = 0; for (int i = 0; i < 32; i += 8) w |= spi(0) << i; return w; }
static int check(u32 len, u32 a0, u32 b0) {
    u32 a = 1, b = 0; if (len == 0 || len > 0x7000 || (len & 3)) return 0;
    for (volatile u32 *p = (u32 *)SRAM_BASE, *e = p + len / 4; p < e; p++) { a += *p; b += a; }
    return a == a0 && b == b0;
}
static int load(u32 adr) {
    SPI_CTRL = 0x401; spi(3); spi(adr >> 16); spi(adr >> 8); spi(adr);     /* mode 0, clk/4 */
    u32 m = word(), len = word(), a = word(), b = word(); int ok = 0;
    if (m == MAGIC && len <= 0x7000 && !(len & 3)) {                      /* checked BEFORE writing SRAM */
        for (u32 i = 0; i < len; i += 4) REG(SRAM_BASE + i) = word();
        ok = check(len, a, b);
    }
    SPI_CTRL = 0x001;
    if (ok) { BOX[1] = len; BOX[2] = a; BOX[3] = b; }
    return ok;
}
void rom_main(void) {
    u32 cause = CRG_RST_CAUSE;
    if (cause & 1) {                                                      /* power-on only */
        DOT_A = 0x04fd02ff; DOT_B = 0x08070605; while (!DOT_IDLE) ;
        GPIO_OUT = DOT_RESULT; GPIO_OE = 0x0f;            /* 0x12 */
        put(DOT_RESULT == 18 ? 'K' : '!');
        BOX[0] = 0;
    } else if (BOX[0] == WARM && check(BOX[1], BOX[2], BOX[3])) { put('W'); goto run; }
    if (load(0)) put('A'); else if (load(0x10000)) put('B');
    else { put('E'); DIAG_SCRATCH0 = 0xBADB0071; for (;;) __asm__ volatile("wfi"); }
run:
    __asm__ volatile("fence.i"); ((void (*)(void))SRAM_BASE)();
    for (;;) ;
}
