// tb_i2c.sv : I2C seen from the wires. Slow rising edges (each wire its own), random stretching, random legal commands, several dividers.
// An observer counts START and STOP on the pins: any that software did not order is a protocol error. Data is checked against a shadow.
`timescale 1ns/1ps
module tb_i2c; reg clk = 0, rst_n = 0, sel = 0, we = 0; always #10 clk = ~clk; reg [11:0] a = 0; reg [31:0] d = 0; wire [31:0] q; wire co, so; tri1 scl_w, sda_w; reg scl = 1, sda = 1; integer rc = 10, rd = 10;
  i2c u(.clk(clk), .rst_n(rst_n), .sel(sel), .we(we), .a(a), .d(d), .q(q), .bad(), .irq(), .scl_oe(co), .sda_oe(so), .scl_i(scl), .sda_i(sda)); wire scl_t, sda_t; tri1 tc, ts; i2c_target t(.scl(tc), .sda(ts));
  // wired-AND of master and target, then a delayed rise. The target sees the same wires.
  assign tc = scl ? 1'bz : 1'b0; assign ts = sda ? 1'bz : 1'b0; wire lc = co | t.sc, ls = so | t.sd;
  always @(lc) if (lc) begin disable upc; scl = 0; end else -> gc; event gc, gs; always @(gc) begin : upc #(rc) if (!lc) scl = 1; end
  always @(ls) if (ls) begin disable ups; sda = 0; end else -> gs; always @(gs) begin : ups #(rd) if (!ls) sda = 1; end
  integer st = 0, sp = 0, wst = 0, wsp = 0, n, k, dv, seed, ops = 0, len, ack_sr = 0; realtime th = 0, tl = 0; always @(negedge sda) if (scl) st++; always @(posedge sda) if (scl) sp++;
  always @(posedge scl) th = $realtime; always @(negedge scl) if (rst_n && $realtime - th < (dv + 1) * 20.0 - rc && th > 0) $fatal(1, "CHECKER scl high only %0t at div %0d", $realtime - th, dv);
  task io(input w, input [11:0] ad, input [31:0] v); begin @(negedge clk); sel = 1; we = w; a = ad; d = v; #1; if (!w) r = q; @(negedge clk); sel = 0; end endtask reg [31:0] r;
  task cmd(input [11:0] c, input wantnack); begin io(1, 0, c); if (c[8]) wst++; if (c[9]) wsp++; do io(0, 4, 0); while (r[0]); if (r[1:0] !== 2 || r[3] || r[2] !== wantnack) $fatal(1, "CHECKER status %h after %h div %0d", r, c, dv); io(1, 4, 2); #1000; if (st != wst || sp != wsp) $fatal(1, "CHECKER start %0d of %0d, stop %0d of %0d after cmd %h, div %0d rise %0d %0d", st, wst, sp, wsp, c, dv, rc, rd); ops++; end endtask
  reg [7:0] sh [0:255]; reg [7:0] p, x; integer divs [0:5]; initial begin divs[0] = 124; divs[1] = 29; divs[2] = 9; divs[3] = 5; divs[4] = 3; divs[5] = 2; if (!$value$plusargs("seed=%d", seed)) seed = 1; n = $urandom(seed); for (k = 0; k < 256; k++) begin sh[k] = $urandom; t.mem[k] = sh[k]; end repeat (4) @(negedge clk); rst_n = 1; dv = 124; #3000;
    for (n = 0; n < 360; n++) begin dv = divs[n / 60]; rc = 5 + $urandom % ((dv + 1) * 8); rd = 5 + $urandom % ((dv + 1) * 8); io(1, 12'h00C, dv); io(1, 12'h010, 16'hffff); p = $urandom; len = 1 + $urandom % 3;
      if ($urandom % 8 == 0) begin cmd(12'h300 | 8'h40, 1); end
      else if ($urandom % 2) begin cmd(12'h1A0, 0); cmd(p, 0); for (k = 0; k < len; k++) begin x = $urandom; sh[8'(p + k)] = x; cmd({k == len - 1 ? 4'h2 : 4'h0, x}, 0); end end
      else begin cmd(12'h1A0, 0); cmd(p, 0); cmd(12'h1A1, 0); for (k = 0; k < len; k++) begin cmd(k == len - 1 ? 12'hE00 : 12'h400, 0); io(0, 8, 0); if (r !== {24'b0, sh[8'(p + k)]}) $fatal(1, "CHECKER read %h want %h div %0d", r, sh[8'(p + k)], dv); end end end
    $display("PASS I2C: %0d commands, %0d START, %0d STOP, all ordered by software", ops, st, sp); $finish; end
  initial begin #900ms $fatal(1, "CHECKER timeout"); end
endmodule
