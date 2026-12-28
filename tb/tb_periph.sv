// tb_periph.sv : UART tolerance and errors, SPI modes, timer, interrupt races. Each block alone.
`timescale 1ns/1ps
module tb_periph;
  reg clk = 0, rst_n = 0; always #10 clk = ~clk; reg we = 0; reg [11:0] a = 0; reg [31:0] d = 0; reg [3:0] s = 0; wire [31:0] q0, q1, q2; wire [2:0] bad; wire i0, i1, i2, tx, sck, cs, mosi; reg rx = 1, miso = 0; reg [8:1] src = 0; wire ie; wire [8:1] pend; wire [31:0] q3;
  uart u0(clk, rst_n, s[0], we, a, d, q0, bad[0], i0, i1, tx, rx); spi u1(clk, rst_n, s[1], we, a, d, q1, bad[1], i2, sck, cs, mosi, miso);
  intc u3(clk, rst_n, s[3], we, a, d, q3, src, pend, ie); wire it; wire [63:0] now; timer u2(clk, rst_n, s[2], we, a, d, q2, it, now);
  reg dsel = 0; wire dm, dw, di, da, db; wire [31:0] dq, dad, ddt; reg dk = 0, de = 0; dma u4(clk, rst_n, dsel, we, a, d, dq, db, di, da, dm, dw, dad, ddt, dk, de, 32'h11223344); integer dn = 0, dfail = -1;
  always @(posedge clk) begin dk <= dm & ~dk; de <= dm & ~dk & (dn == dfail); if (dm & ~dk) dn <= dn + 1; end
  task dwr(input [11:0] ad, input [31:0] v); begin @(negedge clk); dsel = 1; we = 1; a = ad; d = v; @(negedge clk); dsel = 0; we = 0; end endtask
  reg lastbad; integer tests = 0;
  task wr(input integer b, input [11:0] ad, input [31:0] v); begin @(negedge clk); s = 0; s[b] = 1; we = 1; a = ad; d = v; #1 lastbad = |bad[1:0]; @(negedge clk); s = 0; we = 0; end endtask
  task rd(input integer b, input [11:0] ad, output [31:0] v); begin @(negedge clk); s = 0; s[b] = 1; we = 0; a = ad; #1 v = b == 0 ? q0 : b == 1 ? q1 : b == 2 ? q2 : q3; @(negedge clk); s = 0; end endtask
  task chk(input c, input string m); begin tests++; if (c !== 1'b1) begin $display("FAIL %s", m); $fatal(1, "CHECKER periph"); end end endtask
  task sendb(input [7:0] c, input realtime bt, input stop); begin rx = 0; #(bt); for (int k = 0; k < 8; k++) begin rx = c[k]; #(bt); end rx = stop; #(bt); rx = 1; end endtask
  reg [31:0] v; integer m, k, n; reg [7:0] mst, slv, got; reg cpol, cpha; realtime bt; reg [7:0] exp [0:255];
  // reference SPI target built from the mode definition: sample on the first edge if CPHA=0, else on the second
  integer ec; reg [7:0] so; always @(sck) if (!cs && ec < 16) begin ec++; if (((ec % 2) == 1) ^ cpha) got = {got[6:0], mosi}; else begin if (!(cpha == 1 && ec == 1)) so = so << 1; #6 miso = so[7]; end end
  initial begin
    repeat (4) @(negedge clk); rst_n = 1; bt = 100 * 20.0; wr(0, 12'h010, 100);
    for (n = -4; n <= 4; n++) begin for (k = 0; k < 12; k++) begin mst = $urandom; sendb(mst, bt * (1.0 + n / 100.0), 1); #(bt/2); rd(0, 12'h004, v); chk(v === {24'b0, mst}, $sformatf("uart baud error %0d %%", n)); end end
    sendb(8'h55, bt, 0); rx = 1; #(bt * 2); rd(0, 12'h008, v); chk(v[4] && !v[2], "uart framing"); wr(0, 12'h018, 2); rd(0, 12'h008, v); chk(!v[4], "uart framing clear");
    rx = 0; #(bt * 40); rd(0, 12'h008, v); rx = 1; #(bt * 2); wr(0, 12'h018, 3); rd(0, 12'h008, v); chk(!v[4] && !v[2], "uart break is one error"); sendb(8'hC3, bt, 1); #bt rd(0, 12'h004, v); chk(v === 32'hC3, "uart after break");
    rx = 0; #60 rx = 1; #(bt * 12); rd(0, 12'h008, v); chk(!v[2] && !v[4], "uart glitch ignored");
    for (k = 0; k < 9; k++) begin exp[k] = $urandom; sendb(exp[k], bt, 1); end #bt rd(0, 12'h008, v); chk(v[3], "uart overrun"); for (k = 0; k < 8; k++) begin rd(0, 12'h004, v); chk(v === {24'b0, exp[k]}, "uart fifo keeps the first 8"); end rd(0, 12'h004, v); chk(v[31], "uart empty flag"); wr(0, 12'h018, 1);
    for (k = 0; k < 9; k++) begin wr(0, 12'h000, 8'h30 + k); chk(!lastbad, "uart fifo accepts 8 plus 1 in flight"); end wr(0, 12'h000, 0); chk(lastbad, "uart full refuses"); wr(0, 12'h014, 2); chk(!i1, "tx irq low while data waits"); wait (i1); rd(0, 12'h008, v); chk(!v[1], "tx idle only after last bit"); #(bt * 11); rd(0, 12'h008, v); chk(v[1], "tx idle");
    for (m = 0; m < 4; m++) for (k = 0; k < 6; k++) for (n = 0; n < 12; n++) begin cpol = m[1]; cpha = m[0]; mst = $urandom; slv = $urandom; wr(1, 12'h008, {22'b0, cpha, cpol, 8'(k)}); #40; ec = 0; got = 0; so = slv; miso = cpha ? 1'bx : slv[7]; wr(1, 12'h008, {21'b0, 1'b1, cpha, cpol, 8'(k)});
      if (cpha) miso = 0; if (cpha) begin so = slv; end wr(1, 12'h000, mst); wr(1, 12'h000, 0); chk(lastbad, "spi busy refuses"); do rd(1, 12'h00C, v); while (v[0]); rd(1, 12'h004, v); chk(got === mst && ec == 16, $sformatf("spi mode %0d div %0d out", m, k)); chk(v[7:0] === slv, $sformatf("spi mode %0d div %0d in %h want %h", m, k, v[7:0], slv)); chk(sck === cpol, "spi idle level"); end
    // timer: write beats tick, 64-bit wrap, compare
    wr(2, 12'h010, 0); wr(2, 12'h004, 32'hFFFFFFFF); wr(2, 12'h000, 32'hFFFFFFF8); chk(now[31:0] >= 32'hFFFFFFF8, "timer write wins"); repeat (12) @(negedge clk); chk(now < 20, "timer 64-bit wrap"); wr(2, 12'h014, 0); v = now[31:0]; repeat (5) @(negedge clk); chk(now[31:0] == v, "timer stop");
    // interrupt controller: priority, threshold, claim, edge set and clear in the same clock
    wr(3, 12'h004, 9'h1FE); wr(3, 12'h008, 32'h17111121); src = 8'b0010_0011; repeat (3) @(negedge clk); chk(ie, "irq raised"); rd(3, 12'h010, v); chk(v == 2, "highest priority first"); repeat (2) @(negedge clk); rd(3, 12'h010, v); chk(v == 1, "tie: lowest number"); rd(3, 12'h010, v); chk(v == 6, "next"); rd(3, 12'h010, v); chk(v == 0, "none left"); chk(!ie, "all in service");
    wr(3, 12'h00C, 1); wr(3, 12'h014, 1); wr(3, 12'h014, 6); repeat (3) @(negedge clk); chk(!ie, "threshold masks"); wr(3, 12'h014, 2); repeat (3) @(negedge clk); chk(ie, "threshold passes"); src = 0; wr(3, 12'h00C, 0);
    @(negedge clk); src[7] = 1; @(negedge clk); src[7] = 0; chk(pend[7], "edge latched"); @(negedge clk); s[3] = 1; we = 1; a = 0; d = 32'h80; src[7] = 1; @(negedge clk); s = 0; we = 0; src[7] = 0; chk(pend[7], "new edge beats clear"); wr(3, 12'h000, 32'h80); chk(!pend[7], "edge cleared");
    // DMA: the bus refuses transfer number k (even = read, odd = write). Stop at once, right code, right count, no further request.
    for (k = 0; k < 8; k++) begin dfail = k; dn = 0; dwr(0, 32'h10000); dwr(4, 32'h12000); dwr(8, 64); dwr(12'h014, 1); dwr(12'h00C, 1); wait (di); repeat (6) @(negedge clk); a = 12'h010; #1 chk(dq[6:0] == {(k % 2) ? 3'd5 : 3'd4, 1'b0, 3'b100}, "dma error code"); a = 12'h018; #1 chk(dq == 4 * (k / 2), "dma count at error"); chk(dn == k + 1, "dma stops at once"); dwr(12'h010, 6); chk(!di, "dma irq cleared"); end
    // DMA control word: both bits, or START while busy, is refused as a whole. ABORT alone stops. (R2-02)
    dfail = -1; dwr(8, 64); a = 0; @(negedge clk); dsel = 1; we = 1; a = 12'h00C; d = 3; #1 chk(db, "idle START+ABORT refused"); @(negedge clk); dsel = 0; we = 0; #1 chk(!da && !di, "idle START+ABORT does nothing");
    for (k = 1; k <= 3; k++) begin dwr(12'h00C, 1); repeat (9 + k) @(negedge clk); dsel = 1; we = 1; a = 12'h00C; d = k; #1 chk(db == (k != 2), "busy control word refused"); @(negedge clk); dsel = 0; we = 0; wait (!da); repeat (2) @(negedge clk); a = 12'h010; #1 chk(k == 2 ? dq[6:0] == 7'b1100100 : dq[2:0] == 3'b010, "refused word has no effect, abort alone works"); a = 12'h018; #1 chk(k == 2 ? dq < 64 : dq == 64, "bytes copied"); dwr(12'h010, 6); end
    $display("PASS peripherals: %0d checks", tests); $finish; end
  initial begin #100ms; $fatal(1, "CHECKER timeout"); end
endmodule
