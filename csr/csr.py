"""csr.py : the ONLY hand-written register description. generate.py reads it.
Access codes: RW, RO, WO, W1C (write one to clear), RC (read has a side effect), MIX (per-field).
Field text: "msb:lsb NAME access reset | meaning".
"""
BASE = 0x10000000
BLOCKS = [
 ("DOT", 0x0000, "dot4 accelerator and legacy service aliases", [
  (0x00,"A","WO",0,"four signed INT8 operands, lane 0 in bits 7:0",["31:0 A WO 0 | operand A"]),
  (0x04,"B","WO",0,"operand B, starts the operation. Bus error while busy",["31:0 B WO 0 | operand B"]),
  (0x08,"RESULT","RO",0,"signed 32-bit sum of products",["31:0 RESULT RO 0 | A0*B0+A1*B1+A2*B2+A3*B3"]),
  (0x0C,"IDLE","RO",1,"",["0:0 IDLE RO 1 | no operation in flight"]),
  (0x10,"GPIO_ALIAS","RW",0,"same flip-flops as GPIO.OUT",["7:0 OUT RW 0 | output value"]),
  (0x14,"UART_ALIAS","WO",0,"same path as UART.TXDATA",["7:0 DATA WO 0 | byte to send"]),
  (0x18,"UART_READY_ALIAS","RO",1,"same as UART.TX_READY",["0:0 READY RO 1 | transmit FIFO not full"])]),
 ("CRG", 0x1000, "clock and reset", [
  (0x00,"ID","RO",0xD0180200,"chip and revision",["31:0 ID RO D0180200 | constant"]),
  (0x04,"CLK_REQ","RW",0,"requested source",["0:0 SEL RW 0 | 0 = clk_ref, 1 = clk_alt"]),
  (0x08,"CLK_STAT","RO",5,"actual source, synchronised",["0:0 REF_ON RO 1 | clk_ref branch enabled","1:1 ALT_ON RO 0 | clk_alt branch enabled","2:2 ACK RO 1 | actual equals requested"]),
  (0x0C,"DIV","RW",0,"system clock = source / (DIV+1), pulse-skipping",["3:0 DIV RW 0 | divider"]),
  (0x10,"RST_CAUSE","RO",1,"cause of the latest reset, held in the always-on domain",["0:0 POR RO 1 | por_n pin","1:1 WDT RO 0 | watchdog","2:2 LOST RO 0 | system clock stopped","3:3 SW RO 0 | software"]),
  (0x14,"SW_RST","WO",0,"any other value is ignored",["15:0 KEY WO 0 | 0x5AFE resets the chip"])]),
 ("PMU", 0x2000, "power and wake", [
  (0x00,"CTRL","RW",0,"",["0:0 SLEEP_EN RW 0 | gate the core clock while the CPU waits in WFI"]),
  (0x04,"WAKE_MASK","RW",0,"interrupt sources that wake the core even if disabled in INTC",["8:1 MASK RW 0 | one bit per IRQ number"]),
  (0x08,"WAKE_STAT","W1C",0,"hardware set wins over a simultaneous clear",["0:0 CPU_IRQ W1C 0 | woken by an enabled CPU interrupt","8:1 SRC W1C 0 | masked sources active at wake"]),
  (0x0C,"SLEEP_CNT","RO",0,"",["15:0 CNT RO 0 | number of completed sleeps, wraps"])]),
 ("INTC", 0x3000, "interrupt controller (NOT a RISC-V PLIC)", [
  (0x00,"PENDING","MIX",0,"level sources follow their block. Edge source 7 is cleared by writing 1",["8:1 PEND MIX 0 | one bit per IRQ number"]),
  (0x04,"ENABLE","RW",0,"",["8:1 EN RW 0 | one bit per IRQ number"]),
  (0x08,"PRIO","RW",0x11111111,"0 = never. Ties go to the lowest number",["2:0 P1 RW 1 | IRQ 1","6:4 P2 RW 1 | IRQ 2","10:8 P3 RW 1 | IRQ 3","14:12 P4 RW 1 | IRQ 4","18:16 P5 RW 1 | IRQ 5","22:20 P6 RW 1 | IRQ 6","26:24 P7 RW 1 | IRQ 7","30:28 P8 RW 1 | IRQ 8"]),
  (0x0C,"THRESH","RW",0,"only a higher priority interrupts",["2:0 T RW 0 | threshold"]),
  (0x10,"CLAIM","RC",0,"read returns the winner and marks it in service",["3:0 ID RC 0 | IRQ number, 0 = none"]),
  (0x14,"COMPLETE","WO",0,"",["3:0 ID WO 0 | IRQ number to end"])]),
 ("UART", 0x4000, "8N1 serial port, 8-byte FIFOs", [
  (0x00,"TXDATA","WO",0,"bus error if the FIFO is full",["7:0 DATA WO 0 | byte to send"]),
  (0x04,"RXDATA","RC",0x80000000,"reading removes the byte",["7:0 DATA RC 0 | received byte","31:31 EMPTY RO 1 | nothing was available"]),
  (0x08,"STATUS","RO",3,"",["0:0 TX_READY RO 1 | FIFO not full","1:1 TX_IDLE RO 1 | FIFO empty and line idle","2:2 RX_AVAIL RO 0 | byte waiting","3:3 OVERRUN RO 0 | byte lost","4:4 FRAME RO 0 | bad stop bit"]),
  (0x0C,"TX_READY","RO",1,"",["0:0 READY RO 1 | FIFO not full"]),
  (0x10,"DIV","RW",434,"clocks per bit, values below 4 act as 4",["15:0 DIV RW 1B2 | 434 = 115200 baud at 50 MHz"]),
  (0x14,"CTRL","RW",0,"",["0:0 RX_IE RW 0 | IRQ 1 while a byte waits","1:1 TX_IE RW 0 | IRQ 2 while the FIFO is empty"]),
  (0x18,"ERRCLR","WO",0,"a simultaneous new error wins",["0:0 OVERRUN WO 0 | clear","1:1 FRAME WO 0 | clear"])]),
 ("SPI", 0x5000, "SPI master, 8-bit, modes 0 to 3", [
  (0x00,"TXDATA","WO",0,"starts a transfer. Bus error while busy",["7:0 DATA WO 0 | byte, highest bit first"]),
  (0x04,"RXDATA","RO",0,"",["7:0 DATA RO 0 | byte received by the last transfer"]),
  (0x08,"CTRL","RW",0x0003,"write only while idle, otherwise bus error",["7:0 DIV RW 3 | SCK = clk / (2*(DIV+1)), 0 acts as 1","8:8 CPOL RW 0 | idle level","9:9 CPHA RW 0 | sample edge","10:10 CS RW 0 | 1 = chip select asserted (pin low)","11:11 IE RW 0 | IRQ 3 while DONE"]),
  (0x0C,"STATUS","MIX",0,"",["0:0 BUSY RO 0 | transfer running","1:1 DONE W1C 0 | transfer finished"])]),
 ("I2C", 0x6000, "single-master I2C, open drain", [
  (0x00,"CMD","WO",0,"one byte with optional START and STOP. Bus error while busy",["7:0 DATA WO 0 | byte to write","8:8 START WO 0 | START first","9:9 STOP WO 0 | STOP after","10:10 READ WO 0 | read instead of write","11:11 NACK WO 0 | answer a read with NACK"]),
  (0x04,"STATUS","MIX",0,"",["0:0 BUSY RO 0 | command running","1:1 DONE W1C 0 | command finished","2:2 RXNACK RO 0 | target did not acknowledge","3:3 TIMEOUT W1C 0 | SCL or SDA stuck low"]),
  (0x08,"RXDATA","RO",0,"",["7:0 DATA RO 0 | byte read"]),
  (0x0C,"DIV","RW",124,"SCL = clk / (4*(DIV+1))",["15:0 DIV RW 7C | 100 kHz at 50 MHz"]),
  (0x10,"TMO","RW",4095,"",["15:0 TMO RW FFF | stretch limit in quarter bits"]),
  (0x14,"CTRL","RW",0,"",["0:0 IE RW 0 | IRQ 4 while DONE"])]),
 ("GPIO", 0x7000, "8 pins", [
  (0x00,"OUT","RW",0,"",["7:0 OUT RW 0 | output value"]),
  (0x04,"OE","RW",0,"",["7:0 OE RW 0 | 1 = drive the pin"]),
  (0x08,"IN","RO",0,"two flip-flop synchronised",["7:0 IN RO 0 | pin level"]),
  (0x0C,"RISE","RW",0,"",["7:0 EN RW 0 | latch rising edges"]),
  (0x10,"FALL","RW",0,"",["7:0 EN RW 0 | latch falling edges"]),
  (0x14,"PEND","W1C",0,"IRQ 5 while nonzero. A simultaneous new edge wins",["7:0 PEND W1C 0 | edge seen"])]),
 ("TIMER", 0x8000, "64-bit timer", [
  (0x00,"TIME_LO","RW",0,"software write wins over the tick",["31:0 LO RW 0 | time"]),
  (0x04,"TIME_HI","RW",0,"a write to either half replaces the tick of that clock, the other half does not change",["31:0 HI RW 0 | time"]),
  (0x08,"CMP_LO","RW",0xFFFFFFFF,"",["31:0 LO RW FFFFFFFF | compare"]),
  (0x0C,"CMP_HI","RW",0xFFFFFFFF,"",["31:0 HI RW FFFFFFFF | compare"]),
  (0x10,"PRESC","RW",49,"",["15:0 P RW 31 | one tick per P+1 clocks, 1 us at 50 MHz"]),
  (0x14,"CTRL","RW",1,"",["0:0 EN RW 1 | count"])]),
 ("WDT", 0x9000, "watchdog, runs on clk_aon", [
  (0x00,"LOAD","RW",0xFFFF,"bus error while SYNC_BUSY",["15:0 LOAD RW FFFF | timeout in clk_aon cycles, 0 acts as 1"]),
  (0x04,"CTRL","RW",0,"once enabled only a reset disables it. Bus error while SYNC_BUSY",["0:0 EN RW 0 | enable (set only)"]),
  (0x08,"KICK","WO",0,"wrong key is a bus error. Bus error while SYNC_BUSY",["15:0 KEY WO 0 | 0x6B1C restarts the count"]),
  (0x0C,"STATUS","RO",0,"",["0:0 SYNC_BUSY RO 0 | settings still travelling to clk_aon"])]),
 ("DMA", 0xA000, "one channel, 32-bit words", [
  (0x00,"SRC","RW",0,"ROM or SRAM. Bus error while busy",["31:0 SRC RW 0 | word-aligned address"]),
  (0x04,"DST","RW",0,"SRAM only. Bus error while busy",["31:0 DST RW 0 | word-aligned address"]),
  (0x08,"LEN","RW",0,"bus error while busy",["15:0 LEN RW 0 | bytes, multiple of 4, 4 to 32768"]),
  (0x0C,"CTRL","WO",0,"START while busy, or both bits together, is a bus error and changes nothing",["0:0 START WO 0 | begin","1:1 ABORT WO 0 | stop after the current word"]),
  (0x10,"STATUS","MIX",0,"",["0:0 BUSY RO 0 | running","1:1 DONE W1C 0 | finished without error","2:2 ERR W1C 0 | stopped by an error or abort","6:4 CODE RO 0 | 1 alignment/length, 2 range, 3 overlap, 4 bus read, 5 bus write, 6 abort"]),
  (0x14,"IE","RW",0,"",["0:0 IE RW 0 | IRQ 6 while DONE or ERR"]),
  (0x18,"COUNT","RO",0,"",["15:0 BYTES RO 0 | bytes completed"])]),
 ("DIAG", 0xB000, "diagnostics and test status", [
  (0x00,"SCRATCH0","RW",0,"",["31:0 V RW 0 | free for software"]),
  (0x04,"SCRATCH1","RW",0,"",["31:0 V RW 0 | free for software"]),
  (0x08,"ERR_ADDR","RO",0,"first bus error since ERR_INFO was cleared",["31:0 ADDR RO 0 | address"]),
  (0x0C,"ERR_INFO","MIX",0,"",["0:0 VALID W1C 0 | an error is recorded","1:1 MASTER RO 0 | 0 CPU, 1 DMA","2:2 WRITE RO 0 | was a write","6:4 CAUSE RO 0 | 1 unmapped, 2 mask/alignment, 3 permission, 4 slave error, 5 timeout, 6 quarantined"]),
  (0x10,"QUAR","W1C",0,"set after a timeout. Cleared by the late reply or by software",["13:0 S W1C 0 | one bit per bus slave"]),
  (0x14,"MBIST_CTRL","WO",0,"DESTROYS all SRAM contents. Wrong key is a bus error",["15:0 KEY WO 0 | 0xB157 starts"]),
  (0x18,"MBIST_STAT","RO",0,"",["0:0 BUSY RO 0 | running","1:1 DONE RO 0 | finished","2:2 FAIL RO 0 | a cell failed"]),
  (0x1C,"MBIST_ADDR","RO",0,"",["12:0 WORD RO 0 | first failing word"]),
  (0x20,"PINS","RO",0,"synchronised",["0:0 TEST_EN RO 0 | test_en pin"])]),
]
IRQS = [(1,"UART_RX","level","byte waiting and RX_IE"),(2,"UART_TX","level","FIFO empty and TX_IE"),(3,"SPI","level","DONE and IE"),(4,"I2C","level","DONE and IE"),(5,"GPIO","level","any PEND bit"),(6,"DMA","level","DONE or ERR, and IE"),(7,"WDT_WARN","edge","edge LOAD/2 of the watchdog count (rounded down)"),(8,"MBIST","level","MBIST finished. No clear bit: pending until the next self-test starts, disable it in INTC")]
