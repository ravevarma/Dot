// tb_cdc.sv : 1) a bundle crosses two unrelated clocks and must arrive whole, once and in order, even when
// every wire of the bundle has its own random delay (scripts/skew.py adds the delays to a copy of cdc_lib.v). 2) the clock switch is swept over phase and ratio.
`timescale 1ns/1ps
module tb_cdc;
  reg ca = 0, cb = 0, ra = 0, rb = 0; realtime pa = 10, pb = 13; always #(pa/2) ca = ~ca; always #(pb/2) cb = ~cb;
  reg v = 0; reg [16:0] d = 0; wire rdy, dv; wire [16:0] q; cdc_handshake #(17) dut(ca, ra, v, d, rdy, cb, rb, dv, q);
  reg [16:0] sb [0:65535]; integer w = 0, r = 0, i;
  always @(posedge ca) if (ra && v && rdy) begin sb[w] = d; w = w + 1; end
  always @(posedge cb) if (rb && dv) begin if (q !== sb[r]) begin $display("FAIL word %0d got %h want %h", r, q, sb[r]); $fatal(1, "CHECKER cdc_data"); end r = r + 1; if (r > w) $fatal(1, "CHECKER cdc_duplicate"); end
  initial begin #50 ra = 1; rb = 1; for (i = 0; i < 40; i++) begin pa = 5 + ($urandom % 3000)/100.0; pb = 5 + ($urandom % 9000)/100.0; repeat (400) begin @(negedge ca); v = $urandom; d = $urandom; end end v = 0; #20000; if (w != r || w < 500) $fatal(1, "CHECKER cdc_count %0d %0d", w, r); $display("PASS handshake: %0d words over 40 clock ratios", w); #1; done1 = 1; end
  // ---- clock switch
  reg done1 = 0; reg cr = 0, cl = 0, co = 0, por = 0; realtime pr = 20, pl = 27; reg al = 1; always #(pr/2) cr = ~cr; always #(pl/2) if (al) cl = ~cl; always #450 co = ~co;
  wire clk, clkc, rst_n; reg sel = 0, we = 0; reg [11:0] a = 0; reg [31:0] wd = 0; wire [31:0] cq; wire ub, uw; wire [31:0] uq; wire un;
  crg_cdc_unit crg(.clk_ref(cr), .clk_alt(cl), .clk_aon(co), .por_n(por), .scan_mode(1'b0), .clk_free(clk), .clk_core(clkc), .rst_n(rst_n), .rst_por_n_aon(un), .core_en(1'b1), .crg_sel(sel), .crg_we(we), .crg_a(a), .wdata(wd), .crg_q(cq), .wdt_sel(1'b0), .wdt_we(1'b0), .wdt_a(12'h0), .wdt_q(uq), .wdt_err(ub), .wdt_warn(uw));
  realtime up = 0, dn = 0, mn; integer shorts = 0, sw = 0, k;
  always @(posedge clk) begin if (rst_n === 1 && dn > 0 && $realtime - dn < mn) shorts++; up = $realtime; end always @(negedge clk) begin if (rst_n === 1 && up > 0 && $realtime - up < mn) shorts++; dn = $realtime; end
  // reset must end cleanly after a clock edge, never close before one
  realtime rel; always @(posedge rst_n) rel = $realtime; always @(posedge clk) if (rst_n === 1 && rel > 0 && $realtime - rel < 2.0 && $realtime != rel) begin $display("FAIL reset released %0.2f ns before the clock edge", $realtime - rel); $fatal(1, "CHECKER reset_release"); end
  task wr(input [11:0] ad, input [31:0] x); begin @(negedge clk); sel = 1; we = 1; a = ad; wd = x; @(negedge clk); sel = 0; we = 0; end endtask
  task st(output [31:0] x); begin @(negedge clk); a = 12'h008; #1 x = cq; end endtask reg [31:0] x; integer t;
  initial begin wait (done1); mn = 4.9; for (k = 0; k < 200; k++) begin pr = 10 + ($urandom % 2000)/100.0; pl = 10 + ($urandom % 3000)/100.0; por = 0; #(3 + ($urandom % 5000)/100.0) por = 1; @(posedge rst_n); repeat (4) @(negedge clk);
      for (int j = 1; j >= 0; j--) begin #(($urandom % 3000)/100.0); wr(12'h004, j); t = 0; do begin st(x); t++; end while (x[2:0] != (j ? 3'b110 : 3'b101) && t < 200); if (t >= 200) $fatal(1, "CHECKER switch_ack"); sw++; end wr(12'h00C, $urandom % 16); repeat (20) @(negedge clk); end
    if (shorts != 0) begin $display("FAIL %0d short clock pulses in %0d switches", shorts, sw); $fatal(1, "CHECKER clk_pulse"); end
    // warm resets: the clock runs while reset ends, so a release that ignores the clock would hit an edge.
    // (Power-on cannot show this: the clock only starts after reset. Mutant F05 escaped until this was added.)
    repeat (120) begin pr = 10 + ($urandom % 2000)/100.0; repeat (4) @(negedge clk); wr(12'h014, 32'h5AFE); @(negedge rst_n); @(posedge rst_n); a = 12'h010; repeat (6) @(negedge clk); if (cq[3:0] != 4'b1000) $fatal(1, "CHECKER sw_reset_cause %b", cq[3:0]); end
    // dead alternate clock: must come back on the reference clock with the right cause
    al = 0; wr(12'h004, 1); @(negedge rst_n); @(posedge rst_n); repeat (6) @(negedge clk); st(x); a = 12'h010; #1 if (x[2:0] != 3'b101 || cq[3:0] != 4'b0100) $fatal(1, "CHECKER lost_clock %b %b", x, cq);
    $display("PASS clock unit: %0d switches, 200 cold and 120 warm resets, no short pulse, recovery from a dead clock", sw); $finish; end
  initial begin #100ms; $fatal(1, "CHECKER timeout"); end
endmodule
