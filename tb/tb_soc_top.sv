// tb_soc_top.sv : full chip through its pins. Random but reproducible clocks (+seed=N).
// Exit is nonzero (via $fatal) on failure or timeout. +expect=K... selects the expected serial text.
`timescale 1ns/1ps
module tb_soc_top;
  reg cr = 0, ca = 0, co = 0, por = 0, test_en = 0, tck = 0, tms = 1, tdi = 0, rx = 1; wire tdo, tx, sck, cs, mo, mi, scl, sda; wire [3:0] gl, gh;
  integer seed, dummy; realtime pr, pa, po; reg alt_run = 1; string exp, got; integer fault;
  soc_top dut(.CLK_REF(cr), .CLK_ALT(ca), .CLK_AON(co), .POR_N(por), .TEST_EN(test_en), .SCAN_MODE(1'b0), .TCK(tck), .TMS(tms), .TDI(tdi), .TDO(tdo), .UART_TX(tx), .UART_RX(rx),
    .SPI_SCK(sck), .SPI_CS_N(cs), .SPI_MOSI(mo), .SPI_MISO(mi), .I2C_SCL(scl), .I2C_SDA(sda), .GPIO({gh, gl}));
  pullup(scl); pullup(sda); pulldown pd[3:0](gl); assign gh = gl;
  flash_model fl(sck, cs, mo, mi); i2c_target tg(scl, sda);
  initial begin
    if (!$value$plusargs("seed=%d", seed)) seed = 1; dummy = seed; dummy = $urandom(dummy);
    if (!$value$plusargs("expect=%s", exp)) exp = "KA?WWWP"; if (!$value$plusargs("memfault=%d", fault)) fault = 0;
    pr = 20.0 + ($urandom % 3000) / 1000.0; pa = 20.0 + ($urandom % 30000) / 1000.0; po = 800.0 + $urandom % 700;
  end
  // jitter up to +/-2 % on every half period
  function realtime jit(input realtime p); jit = p / 2.0 * (0.98 + ($urandom % 41) / 1000.0); endfunction
  initial begin #(1 + $urandom % 40); forever #(jit(pr)) cr = ~cr; end
  initial begin #(1 + $urandom % 40); forever begin #(jit(pa)); if (alt_run) ca = ~ca; end end
  initial begin #(1 + $urandom % 900); forever #(jit(po)) co = ~co; end
  initial begin #(500 + $urandom % 3000) por = 1; if (seed % 4 == 0) begin #(200 + $urandom % 9000) por = 0; #(3 + $urandom % 60) por = 1; got = ""; end end   // brown-out: short second reset
  // clock monitor: while the system is out of reset no pulse may be shorter than 8.5 ns
  realtime up, dn; integer nedge = 0, short_p = 0;
  always @(posedge dut.u_core.clk) begin up = $realtime; nedge++; if (dut.u_core.rst_n === 1 && nedge > 2 && up - dn < 8.5) begin short_p++; end end
  always @(negedge dut.u_core.clk) begin dn = $realtime; if (dut.u_core.rst_n === 1 && nedge > 1 && dn - up < 8.5) short_p++; end
  always @(short_p) if (short_p > 0) begin $display("FAIL clock pulse too short at %t", $realtime); $fatal(1, "CHECKER clk_pulse"); end
  // unknown values on the bus, one-hot strobes
  always @(posedge dut.u_core.clkc) if (dut.u_core.rst_n) begin
    if (^{dut.u_core.stb, dut.u_core.m_req, dut.u_core.m_ack} === 1'bx) $fatal(1, "CHECKER xprop");
    if ((dut.u_core.stb & (dut.u_core.stb - 1)) != 0) $fatal(1, "CHECKER onehot"); if (&dut.u_core.m_ack) $fatal(1, "CHECKER two_acks"); end
  // serial terminal measured on the pin in chip clocks (the divider is relative to the chip clock)
  task automatic ticks(input integer n); repeat (n) @(posedge dut.u_core.clk); endtask
  reg [7:0] ch; integer i;
  always @(negedge tx) if (dut.u_core.rst_n) begin : rxd ticks(217); for (i = 0; i < 8; i++) begin ticks(434); ch[i] = tx; end ticks(434);
    if (tx !== 1) $fatal(1, "CHECKER uart_stop"); got = {got, string'(ch)}; $write("%c", ch); if (ch == "?") send("R"); end
  task automatic send(input [7:0] c); begin rx = 0; ticks(434); for (int k = 0; k < 8; k++) begin rx = c[k]; ticks(434); end rx = 1; end endtask
  always @(dut.u_core.u_diag.s1) if ($test$plusargs("trace")) $display("SCRATCH1 %0d", dut.u_core.u_diag.s1);
  always @(dut.u_core.u_diag.s1) if (dut.u_core.u_diag.s1 == 32'hDEADC10C) alt_run = 0;
  // planted memory fault: one cell of bank 3 cannot hold a 1. The self-test at the end must find it.
  always @(negedge dut.u_core.clkc) if (fault != 0) dut.u_core.u_sram.g_bank[3].u_ram.mem[11'h400][5] = 1'b0;
  // the clock may restart only for a masked source or for an interrupt that really ends WFI (R2-03)
  reg ce_q = 1; integer aw = 0; always @(negedge dut.u_core.clk) if (dut.u_core.rst_n === 1) begin if (dut.u_core.core_en && !ce_q && !(|(dut.u_core.u_pmu.pend & dut.u_core.u_pmu.mask))) aw = 4; else if (aw > 0) begin aw--; if (aw == 0 && dut.u_core.c_wfi) $fatal(1, "CHECKER useless_wake"); end ce_q = dut.u_core.core_en; end else begin aw = 0; ce_q = 1; end
  wire [31:0] st = dut.u_core.u_diag.s0;
  always @(st) if (st[31:16] == 16'h600D || st[31:20] == 12'hBAD) begin #1000;
    if (st == 32'hBADB0071 && exp == "KE") begin #250000; if (got != "KE") $fatal(1, "terminal %s", got); $display("\nPASS seed %0d refused both damaged images", seed); $finish; end
    else if (st == 32'hBAD000FF && fault != 0) begin $display("\nPASS MBIST found the planted memory fault"); $finish; end
    else if (st[31:16] == 16'h600D && got == exp && fault == 0) begin $display("\nPASS seed %0d checks %0d clocks %0d ref %.2f alt %.2f aon %.0f ns", seed, st[15:0], nedge, pr, pa, po); $finish; end
    else begin $display("\nFAIL seed %0d status %h terminal %s cause %0d ref %.2f alt %.2f aon %.0f ns", seed, st, got, dut.u_core.u_crg.cause, pr, pa, po); $fatal(1, "CHECKER selftest"); end end
  integer tmo; initial begin if (!$value$plusargs("tmo=%d", tmo)) tmo = 120; repeat (tmo) #1ms; $display("\nFAIL seed %0d TIMEOUT status %h pc %h terminal %s", seed, st, dut.u_core.u_cpu.pc, got); $fatal(1, "CHECKER timeout"); end
endmodule
