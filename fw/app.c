/* app.c : DOT-180 self-test, runs from SRAM. Reports through DIAG.SCRATCH0:
   0x600Dnnnn = nnnn checks passed and SRAM self-test passed, 0xBADxxxxx = failed at check xxxxx. */
#include "dot180.h"
typedef unsigned u32; typedef signed char s8;
#define CSRR(r) ({ u32 v; __asm__ volatile("csrr %0," #r : "=r"(v)); v; })
#define CSRS(r, x) __asm__ volatile("csrs " #r ",%0" :: "r"(x))
#define CSRC(r, x) __asm__ volatile("csrc " #r ",%0" :: "r"(x))
#define BOX ((volatile u32 *)0x17FE0)
#define WARM 0x5741524Du
extern u32 jump_ret; void jump_to(u32 a);
const volatile u32 seed_word __attribute__((section(".rodata.seed"))) = 0x5EED0001;   /* patched per run */
volatile u32 t_n; static volatile u32 t_cause, t_val, irq_id, irq_n, tmr_n; static u32 rng, checks;
static void fail(u32 n) { DIAG_SCRATCH0 = 0xBAD00000u | n; for (;;) ; }
static void ok(u32 n, int c) { if (!c) fail(n); checks++; }
static u32 rnd(void) { rng ^= rng << 13; rng ^= rng >> 17; rng ^= rng << 5; return rng; }
static void put(int c) { while (!(UART_TX_READY & 1)) ; UART_TXDATA = c; }
u32 on_trap(u32 cause, u32 pc, u32 val) {
    if (cause == 0x80000007u) { tmr_n++; TIMER_CMP_HI = ~0u; return pc; }
    if (cause == 0x8000000bu) {
        u32 id = INTC_CLAIM; irq_id = id; irq_n++;
        if (id == IRQ_GPIO) GPIO_PEND = 0xff; else if (id == IRQ_DMA) DMA_STATUS = 6; else if (id == IRQ_WDT_WARN) INTC_PENDING = 1 << 7;
        else if (id == IRQ_UART_RX) t_val = UART_RXDATA; else if (id == IRQ_SPI) SPI_STATUS = 2; else if (id == IRQ_I2C) I2C_STATUS = 2; else if (id == IRQ_UART_TX) UART_CTRL = 0;
        INTC_COMPLETE = id; return pc;
    }
    t_cause = cause; t_val = val; t_n++;
    if (cause == 1 || cause == 0) return jump_ret;
    if (cause == 8) { CSRS(mstatus, 0x1800); return pc + 4; }                               /* ecall from user mode: return as machine */
    return pc + 4;
}
static int faults(u32 a, int wr, int size, u32 want) {      /* does this access trap with cause "want"? */
    t_n = 0; t_cause = 99;
    if (size == 4) { if (wr) *(volatile u32 *)a = 0; else (void)*(volatile u32 *)a; }
    else if (size == 2) { if (wr) *(volatile short *)a = 0; else (void)*(volatile short *)a; }
    else { if (wr) *(volatile s8 *)a = 0; else (void)*(volatile s8 *)a; }
    return want == 0 ? t_n == 0 : (t_n == 1 && t_cause == want);
}
static u32 now(void) { return TIMER_TIME_LO; }
static void wait_irq(u32 n0) { u32 t = now(); while (irq_n == n0 && now() - t < 20000) ; }
static int i2c(u32 cmd) { I2C_CMD = cmd; while (I2C_STATUS & 1) ; u32 s = I2C_STATUS; I2C_STATUS = 0xA; return s; }
static u32 spi(u32 v) { SPI_TXDATA = v; while (SPI_STATUS & 1) ; return SPI_RXDATA; }
static int dma(u32 s, u32 d, u32 n) { DMA_SRC = s; DMA_DST = d; DMA_LEN = n; DMA_CTRL = 1; while (DMA_STATUS & 1) ; u32 r = DMA_STATUS; DMA_STATUS = 6; return r; }
static u32 buf[96], dst[96]; static const s8 ext[4] = {-128, 127, -1, 0};

static void test_cpu(void) {
    u32 s = 0; for (u32 a = 0; a < 0x2000; a += 4) s += REG(a); ok(1, s == 0);              /* ROM signature */
    volatile int x = -2147483647 - 1, y = -1, z = 0; ok(2, x / y == x); ok(3, x % y == 0);
    ok(4, x / z == -1); ok(5, x % z == x); ok(6, (u32)x / 3u == 0x2AAAAAAAu);
    ok(7, (int)(((long long)x * x) >> 32) == 0x40000000);
    t_n = 0; __asm__ volatile(".word 0xffffffff"); ok(8, t_n == 1 && t_cause == 2);
    t_n = 0; __asm__ volatile(".word 0x100522af"); ok(9, t_n == 1 && t_cause == 2);          /* LR.W: not implemented */
    t_n = 0; __asm__ volatile("ecall"); ok(10, t_cause == 11);
    ok(11, faults(SRAM_BASE + 0x6001, 0, 4, 4)); ok(12, faults(SRAM_BASE + 0x6001, 1, 2, 6));
    t_n = 0; jump_to(0x10000000); ok(13, t_n == 1 && t_cause == 1);                            /* no execute from registers */
    t_n = 0; jump_to(0x20000000); ok(14, t_n == 1 && t_cause == 1);
}
/* user mode: may compute and call the kernel, may not touch machine registers unless allowed */
extern u32 user_probe(u32 want_counter);
static void test_priv(void) {
    CSRC(mcounteren, 7); ok(30, user_probe(0) == 0x21); CSRS(mcounteren, 1); ok(31, user_probe(1) == 0x01);      /* bit 5: cycle refused, bit 0: mscratch refused */
    t_n = 0; __asm__ volatile("ebreak"); ok(32, t_n == 1 && t_cause == 3);
    __asm__ volatile("csrw mcycleh, zero; csrw mcycle, %0" :: "r"(-40)); for (volatile int i = 0; i < 10; i++) ; ok(33, CSRR(mcycleh) == 1 && CSRR(cycleh) == 1);
    __asm__ volatile("csrw minstreth, zero; csrw minstret, %0" :: "r"(-5)); for (volatile int i = 0; i < 10; i++) ; ok(34, CSRR(minstreth) == 1 && CSRR(instreth) == 1);
    __asm__ volatile("csrw minstret, zero"); u32 a = CSRR(minstret); ok(35, a <= 2); a = CSRR(time); ok(36, TIMER_TIME_LO - a < 4 && CSRR(timeh) == TIMER_TIME_HI);
    __asm__ volatile("csrw mscratch, %0" :: "r"(0x12345678)); ok(37, CSRR(mscratch) == 0x12345678); ok(38, CSRR(mhartid) == 0 && CSRR(misa) == 0x40101100);
}
static void test_bus(void) {
    static const u32 hole[] = {0x2000, 0xFFFC, 0x18000, 0x0FFFFFFC, 0x1000C000, 0x10010000, 0x80010000, 0x00110000, 0x20000000, 0xFFFFFFFC};
    for (u32 i = 0; i < 10; i++) { ok(100 + i, faults(hole[i], 0, 4, 5)); ok(110 + i, faults(hole[i], 1, 4, 7)); }
    DIAG_ERR_INFO = 1; faults(0x2004, 1, 4, 7);
    ok(120, DIAG_ERR_ADDR == 0x2004 && DIAG_ERR_INFO == 0x15);
    ok(121, faults(0, 1, 4, 7)); ok(122, (DIAG_ERR_INFO = 1, faults(0x1FFC, 1, 4, 7)) && (DIAG_ERR_INFO >> 4) == 3);
    ok(123, faults(0x10007000, 1, 1, 7)); ok(124, faults(0x10007000, 0, 2, 5));                /* registers want 32 bits */
    ok(125, faults(0x10000000, 0, 4, 5)); ok(126, faults(0x10000008, 1, 4, 7));               /* wrong direction */
    ok(127, faults(0x10005010, 0, 4, 5)); ok(128, faults(0x17FDC, 0, 1, 0)); ok(129, faults(0x1FFC, 0, 4, 0));
    DOT_GPIO_ALIAS = 0x05; ok(130, GPIO_OUT == 5); GPIO_OUT = 0x0A; ok(131, DOT_GPIO_ALIAS == 10); ok(132, DOT_UART_READY_ALIAS == UART_TX_READY);
}
static void test_dot(void) {
    for (int i = 0; i < 60; i++) {
        u32 a = rnd(), b = rnd(); if (i < 16) { a = (ext[i & 3] & 0xff) * 0x01010101u; b = (ext[i >> 2] & 0xff) * 0x01010101u; }
        int e = 0; for (int k = 0; k < 32; k += 8) e += (s8)(a >> k) * (s8)(b >> k);
        DOT_A = a; DOT_B = b; while (!DOT_IDLE) ; ok(200 + i, (int)DOT_RESULT == e); if (i == 0) ok(299, DOT_RESULT == 65536);
    }
}
static void test_time(void) {
    TIMER_PRESC = 9; TIMER_TIME_HI = 0; TIMER_TIME_LO = 0xFFFFFFF0u; TIMER_CMP_HI = 1; TIMER_CMP_LO = 4;      /* crosses 32 bits */
    CSRS(mie, 0x880); CSRS(mstatus, 8); PMU_CTRL = 1; u32 c = PMU_SLEEP_CNT;
    while (!tmr_n) __asm__ volatile("wfi"); ok(300, tmr_n == 1 && TIMER_TIME_HI == 1); ok(301, PMU_SLEEP_CNT != c); ok(302, PMU_WAKE_STAT & 1); PMU_WAKE_STAT = 1;
    /* a masked source wakes the clock although the CPU does not take it as an interrupt. The CPU itself stays in WFI until the timer. */
    INTC_ENABLE = 0; UART_CTRL = 0; PMU_WAKE_MASK = 1 << IRQ_UART_TX; UART_CTRL = 2; for (volatile int i = 0; i < 4; i++) ; c = PMU_SLEEP_CNT;      /* wake reason already present: must not sleep at all */
    u32 k = tmr_n; TIMER_CMP_LO = TIMER_TIME_LO + 30; TIMER_CMP_HI = TIMER_TIME_HI; while (tmr_n == k) __asm__ volatile("wfi"); ok(303, PMU_SLEEP_CNT == c); UART_CTRL = 0; PMU_WAKE_MASK = 1 << IRQ_GPIO;
    GPIO_OE = 0x0f; GPIO_OUT = 0; GPIO_RISE = 0; GPIO_FALL = 0; GPIO_PEND = 0xff; c = PMU_SLEEP_CNT; k = tmr_n; TIMER_CMP_LO = TIMER_TIME_LO + 30; TIMER_CMP_HI = TIMER_TIME_HI; while (tmr_n == k) __asm__ volatile("wfi"); ok(304, PMU_SLEEP_CNT == c + 1 && !(PMU_WAKE_STAT >> 1)); PMU_WAKE_MASK = 0; PMU_WAKE_STAT = ~0u;
}
static void test_io(void) {
    u32 n; GPIO_OE = 0x0f; GPIO_OUT = 0; GPIO_RISE = 0x10; GPIO_FALL = 0x20; n = now(); while (now() - n < 3) ; GPIO_PEND = 0xff; INTC_ENABLE = 1 << IRQ_GPIO;
    n = irq_n; GPIO_OUT = 1; wait_irq(n); ok(400, irq_id == IRQ_GPIO && irq_n == n + 1); GPIO_OUT = 9; n = now(); while (now() - n < 3) ; ok(401, (GPIO_IN >> 4) == 9);
    n = irq_n; GPIO_OUT = 2; for (volatile int i = 0; i < 20; i++) ; ok(402, irq_n == n); GPIO_OUT = 0; wait_irq(n); ok(403, irq_n == n + 1);

    SPI_CTRL = 0x401; spi(0x9f); u32 id = spi(0) << 16; id |= spi(0) << 8; id |= spi(0); SPI_CTRL = 1; ok(410, id == 0xEF4015);
    SPI_CTRL = 0x301; SPI_CTRL = 0x701; spi(0x9f); id = spi(0) << 16; id |= spi(0) << 8; id |= spi(0); SPI_CTRL = 0x301; ok(411, id == 0xEF4015);  /* mode 3 */
    SPI_CTRL = 1; n = irq_n; INTC_ENABLE = 1 << IRQ_SPI; SPI_CTRL = 0x83f; SPI_STATUS = 2; SPI_TXDATA = 0; ok(412, faults(0x10005000, 1, 4, 7)); wait_irq(n); ok(413, irq_id == IRQ_SPI);
    I2C_DIV = 9; I2C_TMO = 100; ok(420, (i2c(0x100 | 0xA0) & 0xC) == 0); ok(421, (i2c(0x05) & 0xC) == 0); u32 v = rnd() & 0xff; ok(422, (i2c(0x200 | v) & 0xC) == 0);
    i2c(0x100 | 0xA0); i2c(0x05); ok(423, (i2c(0x100 | 0xA1) & 0xC) == 0); i2c(0xE00); ok(424, I2C_RXDATA == v);          /* repeated START, read back */
    ok(425, i2c(0x300 | 0x40) & 4);                                                                                        /* nobody there: NACK */
    ok(426, i2c(0x100 | 0xA2) & 8); n = now(); while (now() - n < 400) ; ok(427, (i2c(0x300 | 0xA0) & 0xC) == 0);       /* clock held low: timeout, then recovery */
    INTC_ENABLE = 1 << IRQ_UART_RX; UART_CTRL = 1; n = irq_n; put('?'); wait_irq(n); ok(430, irq_id == IRQ_UART_RX && t_val == 'R'); UART_CTRL = 0; ok(431, UART_RXDATA >> 31);
    n = irq_n; INTC_ENABLE = 1 << IRQ_UART_TX; UART_CTRL = 2; wait_irq(n); ok(432, irq_id == IRQ_UART_TX);
}
static void test_dma(void) {
    for (int i = 0; i < 96; i++) { buf[i] = rnd(); dst[i] = 0xA5A5A5A5; } u32 b = (u32)buf, d = (u32)dst;
    u32 k = rnd() % 60 + 4; ok(500, dma(b, d + 4, k * 4) == 2); int good = dst[0] == 0xA5A5A5A5 && dst[k + 1] == 0xA5A5A5A5; for (u32 i = 0; i < k; i++) good &= dst[i + 1] == buf[i]; ok(501, good);
    ok(502, dma(0x100, d, 64) == 2 && dst[3] == REG(0x10C)); ok(503, dma(b + 1, d, 4) == 0x14); ok(504, dma(b, d, 0) == 0x14); ok(505, dma(b, 0x100, 4) == 0x24);
    ok(506, dma(0x10000000, d, 4) == 0x24); ok(507, dma(0x1FFC, d, 8) == 0x24); ok(508, dma(b, 0x17FFC, 8) == 0x24); ok(509, dma(b, b + 4, 16) == 0x34); ok(510, dma(0xFFFFFFFC, d, 8) == 0x24);
    u32 e1 = buf[4], e2 = buf[7]; ok(511, dma(b + 4, b, 32) == 2 && buf[3] == e1 && buf[6] == e2);                         /* downward overlap is legal */
    /* CPU and DMA together, then completion interrupt */
    INTC_ENABLE = 1 << IRQ_DMA; DMA_IE = 1; u32 n = irq_n; DMA_SRC = b; DMA_DST = d; DMA_LEN = 384; DMA_CTRL = 1; u32 x = 0; ok(512, faults(0x1000A000, 1, 4, 7));
    for (int i = 0; i < 40; i++) { u32 r = rnd(); REG(0x17000 + 4 * (r & 63)) = r; x += REG(0x17000 + 4 * (r & 63)) != r; } wait_irq(n); ok(513, irq_id == IRQ_DMA && !x && dst[95] == buf[95]);
    DMA_IE = 0; DMA_CTRL = 1; DMA_CTRL = 2; while (DMA_STATUS & 1) ; ok(514, (DMA_STATUS & 0x76) == 0x64 && DMA_COUNT < 384); DMA_STATUS = 6;
    /* random store sizes against a shadow copy kept in another bank */
    s8 *p = (s8 *)0x12C00; s8 *q = (s8 *)0x14C00; for (int i = 0; i < 64; i++) { ((u32 *)p)[i] = 0; ((u32 *)q)[i] = 0; }
    for (int i = 0; i < 200; i++) { u32 r = rnd(), o = r >> 24, v2 = rnd(); if ((r & 3) == 0) { p[o] = v2; q[o] = v2; } else if ((r & 3) == 1) { o &= 254; *(short *)(p + o) = v2; q[o] = v2; q[o + 1] = v2 >> 8; }
        else { o &= 252; *(u32 *)(p + o) = v2; for (int j = 0; j < 4; j++) q[o + j] = v2 >> (8 * j); } }
    good = 1; for (int i = 0; i < 64; i++) good &= ((u32 *)p)[i] == ((u32 *)q)[i]; ok(515, good);
}
static void test_clock(void) {
    ok(600, (CRG_CLK_STAT & 7) == 5); CRG_CLK_REQ = 1; u32 n = 0; while (!(CRG_CLK_STAT & 4) && n++ < 1000) ; ok(601, CRG_CLK_STAT == 6);
    CRG_DIV = 3; for (volatile int i = 0; i < 10; i++) ; CRG_DIV = 0; CRG_CLK_REQ = 0; n = 0; while (CRG_CLK_STAT != 5 && n++ < 1000) ; ok(602, CRG_CLK_STAT == 5);
}
static void wdt_wait(void) { while (WDT_STATUS & 1) ; }
int main(void) {
    u32 stage = BOX[0] == WARM ? BOX[4] : 0, cause = CRG_RST_CAUSE; rng = seed_word | 1; checks = stage ? BOX[5] : 0;
    if (stage == 0) {
        ok(20, cause == 1); test_cpu(); test_priv(); test_bus(); test_dot(); test_time(); test_io(); test_dma(); test_clock();
        TIMER_PRESC = 49; ok(700, faults(0x10009008, 1, 4, 7)); INTC_ENABLE = 1 << IRQ_WDT_WARN; u32 n = irq_n; t_n = 0; WDT_LOAD = 200; WDT_LOAD = 201; ok(701, t_n == 1 && t_cause == 7 && WDT_LOAD == 200); wdt_wait(); WDT_CTRL = 1; wdt_wait();
        for (int i = 0; i < 4; i++) { u32 t = now(); while (now() - t < 12) ; WDT_KICK = 0x6B1C; wdt_wait(); } ok(702, irq_n == n);       /* kicked: no warning */
        WDT_CTRL = 0; wdt_wait(); ok(703, WDT_CTRL == 1); wait_irq(n); ok(704, irq_id == IRQ_WDT_WARN);
        BOX[4] = 1; BOX[5] = checks; BOX[0] = WARM; for (;;) __asm__ volatile("wfi");                                                    /* expires while asleep */
    }
    if (stage == 1) { ok(710, cause == 2); ok(711, WDT_CTRL == 0 && WDT_LOAD == 0xffff); BOX[4] = 2; BOX[5] = checks; CRG_SW_RST = 1; ok(712, 1); BOX[5] = checks; CRG_SW_RST = 0x5AFE; for (;;) ; }
    if (stage == 2) { ok(720, cause == 8); BOX[4] = 3; BOX[5] = checks; CRG_CLK_REQ = 1; while (CRG_CLK_STAT != 6) ; DIAG_SCRATCH1 = 0xDEADC10C; for (;;) ; }   /* bench stops clk_alt */
    ok(730, cause == 4); ok(731, CRG_CLK_STAT == 5); put('P'); while (!(UART_STATUS & 2)) ;
    BOX[0] = 0; DIAG_SCRATCH1 = checks; ((void (*)(void))0x10)(); return 0;
}
