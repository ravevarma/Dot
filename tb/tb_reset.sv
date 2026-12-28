// tb_reset.sv : reset length and watchdog timing, swept. Grew out of review round 1 (R1-01, R1-02).
`timescale 1ns/1ps
module tb_reset; reg cr = 0, ca = 0, co = 0, por = 1, aon_run = 1; realtime pr = 20, po = 1000; always #(pr/2) cr = ~cr; always #11 ca = ~ca; always #(po/2) if (aon_run) co = ~co;
  reg cs = 0, ws = 0, we = 0; reg [11:0] a = 0; reg [31:0] d = 0; wire clk, rst_n, err, warn; wire [31:0] cq, wq;
  crg_cdc_unit u(.clk_ref(cr), .clk_alt(ca), .clk_aon(co), .por_n(por), .scan_mode(1'b0), .core_en(1'b1), .clk_free(clk), .clk_core(), .rst_n(rst_n), .rst_por_n_aon(), .crg_sel(cs), .crg_we(we), .crg_a(a), .wdata(d), .crg_q(cq), .wdt_sel(ws), .wdt_we(we), .wdt_a(a), .wdt_q(wq), .wdt_err(err), .wdt_warn(warn));
  integer ticks = 0, k, n, tw, te, seen, checks = 0; realtime fell, w; always @(posedge co) ticks = ticks + 1; always @(negedge rst_n) fell = $realtime; integer tf; always @(negedge rst_n) tf = ticks;
  task chk(input c, input string m); begin checks++; if (c !== 1'b1) begin $display("FAIL %s", m); $fatal(1, "CHECKER reset"); end end endtask
  task wr(input isw, input [11:0] ad, input [31:0] v); begin @(negedge clk); ws = isw; cs = !isw; we = 1; a = ad; d = v; @(negedge clk); ws = 0; cs = 0; we = 0; end endtask
  task sync; begin @(negedge clk); a = 12'h00C; #1; while (wq[0]) begin @(negedge clk); #1; end end endtask
  task up(input [3:0] cause); begin @(posedge rst_n); chk(ticks - tf >= 8, $sformatf("reset only %0d ticks, cause %b", ticks - tf, cause)); repeat (6) @(negedge clk); a = 12'h010; #1 chk(cq[3:0] == cause, "cause"); end endtask
  // monitors: the edge that loads the counter is edge 0
  reg ld; integer tl = 0; always @(posedge co) begin ld = u.cmd_v; #1 if (ld) tl = ticks; if (u.expired && te < 0) te = ticks - tl; end
  always @(posedge clk) if (rst_n && warn) begin tw = ticks - tl; seen++; end     // sampled like the interrupt controller does
  initial begin #15 por = 0; #5000 por = 1; up(1);
    // por_n pulses from 0.5 ns to 20 us at any phase and clock ratio. Also a second pulse in the middle of the counted reset.
    for (k = 0; k < 300; k++) begin pr = 20 + ($urandom % 3000)/100.0; po = 700 + $urandom % 900; #($urandom % 3000); w = (k < 150) ? 0.5 + ($urandom % 2000)/10.0 : 200 + $urandom % 20000; por = 0; #(w) por = 1; #0.2 chk(!rst_n, "por acts at once");
      if (k % 5 == 0) begin #($urandom % 4000); if (!rst_n) begin por = 0; tf = ticks; #3 por = 1; tf = ticks; end end up(1); end
    for (k = 0; k < 20; k++) begin #($urandom % 3000) wr(0, 12'h014, 32'h5AFE); @(negedge rst_n); up(8); end
    // watchdog: warning at edge LOAD/2, timeout at edge LOAD, reset one edge later, counted from the last start or kick
    for (k = 0; k < 60; k++) begin n = (k < 12) ? k : 12 + $urandom % 300; wr(1, 0, n); sync; tw = -1; te = -1; seen = 0; wr(1, 12'h004, 1);
      if (n > 60) repeat (k % 4) begin sync; repeat ($urandom % (n / 2 - 12)) @(posedge co); wr(1, 12'h008, 32'h6B1C); end
      @(negedge rst_n); #1; chk(te == (n ? n : 1), $sformatf("LOAD %0d timeout at %0d", n, te)); chk(tf - tl == te + 1, "reset one edge later");
      if (n >= 12) chk(tw == n / 2 && seen == 1, $sformatf("LOAD %0d warning at %0d, %0d times", n, tw, seen)); if (n < 2) chk(seen == 0, "no warning for LOAD 0 and 1"); up(2); end
    aon_run = 0; #100 por = 0; #100 por = 1; #200000 chk(!rst_n, "no release without clk_aon"); aon_run = 1; up(1);
    $display("PASS reset and watchdog timing: %0d checks", checks); $finish; end
  initial begin #400ms; $fatal(1, "CHECKER timeout"); end endmodule
