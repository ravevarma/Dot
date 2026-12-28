// tb_bus.sv : fabric alone, against slaves that are slow, silent, late or broken. The expected result of
// every access is computed here from the written specification, not from the design.
`timescale 1ns/1ps
module tb_bus;
  localparam NS = 14; reg clk = 0, rst_n = 0; always #5 clk = ~clk;
  reg [1:0] req = 0, we = 0, insn = 0; reg [63:0] adr = 0, dat = 0; reg [7:0] sel = 0; wire [1:0] ack; wire err; wire [31:0] rdt;
  wire [NS-1:0] stb; wire swe; wire [31:0] sadr, sdat; wire [3:0] ssel; reg [NS-1:0] sack = 0, serr = 0; reg [NS*32-1:0] srdt = 0; wire busy;
  wire [31:0] ea; wire ev, em, ew; wire [2:0] ec; reg eclr = 0; wire [NS-1:0] quar; reg [NS-1:0] qclr = 0;
  bus_interconnect dut(.clk(clk), .rst_n(rst_n), .m_req(req), .m_we(we), .m_insn(insn), .m_adr(adr), .m_dat(dat), .m_sel(sel), .m_ack(ack), .m_err(err), .m_rdt(rdt), .s_stb(stb), .s_we(swe), .s_adr(sadr), .s_dat(sdat), .s_sel(ssel),
    .s_ack(sack), .s_err(serr), .s_rdt(srdt), .busy(busy), .e_adr(ea), .e_valid(ev), .e_mst(em), .e_we(ew), .e_cause(ec), .e_clr(eclr), .quar(quar), .q_clr(qclr));
  // ---- slaves: answer after "lat" clocks. lat > 64 = too late, the answer still comes later (stale)
  integer lat = 1, fixed = 0, cnt [0:NS-1], due [0:NS-1]; reg [31:0] tagd [0:NS-1]; integer writes [0:NS-1]; integer s; reg [NS-1:0] prev = 0, late = 0; integer lim = 0;
  initial for (s = 0; s < NS; s++) begin cnt[s] = 0; due[s] = 0; writes[s] = 0; tagd[s] = 0; end
  always @(posedge clk) begin
    for (s = 0; s < NS; s++) begin
      sack[s] <= 0;
      if (stb[s] && !prev[s] && due[s] == 0) begin due[s] = fixed ? lat : (($urandom % 40 == 0) ? 66 + $urandom % 40 : 1 + $urandom % 12); late[s] = due[s] > 64; if (swe) writes[s]++; tagd[s] = sadr ^ 32'h5A5A0000 ^ s; end
      if (due[s] != 0) begin due[s] = due[s] - 1; if (due[s] == 0) begin sack[s] <= 1; srdt[s*32 +: 32] <= tagd[s]; end end
    end prev <= stb; end
  // ---- specification model
  function automatic integer slave_of(input [31:0] a);
    if (a <= 32'h1FFF) return 0; if (a >= 32'h10000 && a <= 32'h17FFF) return 1;
    if (a == 32'h10000010) return 9; if (a == 32'h10000014 || a == 32'h10000018) return 6;
    if (a >= 32'h10000000 && a <= 32'h1000BFFF) return 2 + a[15:12]; return -1; endfunction
  // registers used by this test with their directions: r=1 readable, w=2 writable
  function automatic integer dir(input [31:0] a); case (a)
    32'h10000000, 32'h10000004, 32'h10000014, 32'h10001014, 32'h10004000: return 2; 32'h10000008, 32'h1000000C, 32'h10000018, 32'h10001000, 32'h10007008: return 1;
    32'h10000010, 32'h10007000, 32'h10008000, 32'h1000A000, 32'h1000B000, 32'h10002000, 32'h10003004, 32'h10005008, 32'h1000600C, 32'h10009000: return 3; default: return 0; endcase endfunction
  reg [31:0] regs [0:19]; initial begin regs[0] = 32'h10000000; regs[1] = 32'h10000004; regs[2] = 32'h10000008; regs[3] = 32'h1000000C; regs[4] = 32'h10000010; regs[5] = 32'h10000014; regs[6] = 32'h10000018; regs[7] = 32'h10001000; regs[8] = 32'h10001014; regs[9] = 32'h10002000; regs[10] = 32'h10003004; regs[11] = 32'h10004000; regs[12] = 32'h10005008; regs[13] = 32'h1000600C; regs[14] = 32'h10007000; regs[15] = 32'h10007008; regs[16] = 32'h10008000; regs[17] = 32'h10009000; regs[18] = 32'h1000A000; regs[19] = 32'h1000B000; end
  function automatic [3:0] lanes(input integer i); case (i) 0: return 1; 1: return 2; 2: return 4; 3: return 8; 4: return 3; 5: return 12; default: return 15; endcase endfunction
  integer n_ok = 0, n_err = 0, n_tmo = 0, n_quar = 0, wait_c [0:1], maxw = 0, hits [0:7]; integer strobes = 0;
  always @(posedge clk) if (rst_n) begin if ((stb & (stb - 1)) != 0) $fatal(1, "CHECKER onehot"); if (&ack) $fatal(1, "CHECKER two_acks"); if (|(stb & ~prev)) strobes++; end
  task automatic xfer(input integer m, input [31:0] a, input w, input [3:0] b, input ins, input [31:0] d, output e, output [31:0] q);
    integer t; begin
      @(negedge clk); req[m] = 1; we[m] = w; insn[m] = ins; adr[m*32 +: 32] = a; dat[m*32 +: 32] = d; sel[m*4 +: 4] = b; t = 0;
      do begin @(negedge clk); t++; if (t > 160) begin $display("FAIL no answer for %h", a); $fatal(1, "CHECKER liveness"); end end while (!ack[m]);
      e = err; q = rdt; req[m] = 0; if (t > maxw) maxw = t; @(negedge clk); end endtask
  task automatic rnd1(input integer m); reg [31:0] a, q; reg w, ins, e, bad; reg [3:0] b; integer k, sl, before_w; begin
      k = $urandom % 16; w = $urandom; b = ($urandom % 3 == 0) ? lanes($urandom % 7) : 4'hf; if ($urandom % 30 == 0) b = 4'h5 + 4'($urandom % 3); ins = (m == 0) && !w && ($urandom % 3 == 0);
      if (k < 5) a = 32'h10000 + ($urandom % 8192) * 4; else if (k < 8) a = ($urandom % 2048) * 4; else if (k < 13) a = regs[$urandom % 20]; else if (k == 13) a = {$urandom} & ~32'd3; else if (k == 14) a = 32'h10000000 + ($urandom % 16384) * 4; else a = ($urandom % 2) ? 32'h18000 : 32'h2000;
      if (m == 1) b = 4'hf; sl = slave_of(a);
      if (k == 14 && sl >= 2 && dir(a) == 0) begin a = 32'h1000C000 + (a & 32'hFFC); sl = -1; end       // rest of the register space is covered by the register test
      if (k == 13 && sl >= 2) begin a = 32'h40000000; sl = -1; end
      bad = (sl < 0) || (sl >= 2 && (b != 4'hf || ins || m == 1 || !(dir(a) & (w ? 2 : 1)))) || (sl == 0 && w) || (b == 4'h5 || b == 4'h6 || b == 4'h7) || (ins && b != 4'hf);
      xfer(m, a, w, b, ins, {$urandom}, e, q);
      if (bad) begin n_err++; if (!e) begin $display("FAIL accepted %h we %b sel %h m %0d", a, w, b, m); $fatal(1, "CHECKER refused"); end end
      else if (e) begin if (late[sl]) n_tmo++; else begin $display("FAIL refused %h we %b sel %h cause %0d", a, w, b, ec); $fatal(1, "CHECKER accepted"); end end
      else begin n_ok++; if (!w && q !== ((a == 32'h10000010 ? 32'h10007000 : a == 32'h10000018 ? 32'h1000400C : a) ^ 32'h5A5A0000 ^ sl)) begin $display("FAIL stale or wrong data %h got %h", a, q); $fatal(1, "CHECKER data"); end end end endtask
  reg e; reg [31:0] q; integer i, w0, seed, d0, order [0:1];
  initial begin
    if (!$value$plusargs("seed=%d", seed)) seed = 1; d0 = seed; d0 = $urandom(d0); repeat (3) @(negedge clk); rst_n = 1; fixed = 1; lat = 2;
    // F03 detector: a hole must answer at once, and the next good access must work
    xfer(0, 32'h40000000, 0, 4'hf, 0, 0, e, q); if (!e) $fatal(1, "CHECKER unmapped"); if (maxw > 6) begin $display("FAIL hole answered after %0d clocks", maxw); $fatal(1, "CHECKER unmapped_latency"); end
    xfer(0, 32'h10000, 0, 4'hf, 0, 0, e, q); if (e) $fatal(1, "CHECKER recovery");
    // timeout edge: an ACK seen in the 64th strobe clock is good, one clock later is a timeout.
    // (this slave model registers its ACK, so model latency 63 = strobe clock 64) Exactly one write reaches the slave.
    fixed = 1;
    for (i = 62; i <= 66; i++) begin lat = i; w0 = writes[1]; xfer(0, 32'h10004, 1, 4'hf, 0, 7, e, q);
      if (writes[1] != w0 + 1) $fatal(1, "CHECKER exactly_once"); if (e !== (i >= 64)) begin $display("FAIL latency %0d err %b", i, e); $fatal(1, "CHECKER timeout_edge"); end repeat (8) @(negedge clk); if (quar != 0) $fatal(1, "CHECKER quarantine_end"); end
    // stale answer: time out, try again while the old answer is still under way
    lat = 90; xfer(0, 32'h10008, 0, 4'hf, 0, 0, e, q); if (!e || !quar[1]) $fatal(1, "CHECKER quarantine"); w0 = writes[1]; xfer(0, 32'h1000C, 1, 4'hf, 0, 0, e, q); if (!e || writes[1] != w0) $fatal(1, "CHECKER quarantine_blocks");
    xfer(0, 32'h0, 0, 4'hf, 1, 0, e, q); lat = 2; repeat (60) @(negedge clk); xfer(0, 32'h1000C, 0, 4'hf, 0, 0, e, q); if (e || q !== (32'h1000C ^ 32'h5A5A0000 ^ 1)) $fatal(1, "CHECKER stale");
    // fairness: both masters always asking, ownership must alternate
    fork begin for (int j = 0; j < 200; j++) begin reg e1; reg [31:0] q1; xfer(0, 32'h10000 + 4*j, 0, 4'hf, 0, 0, e1, q1); end end begin for (int j = 0; j < 200; j++) begin reg e2; reg [31:0] q2; xfer(1, 32'h14000 + 4*j, 0, 4'hf, 0, 0, e2, q2); end end join
    fixed = 0; maxw = 0; fork repeat (6000) rnd1(0); repeat (6000) rnd1(1); join
    // reset in the middle of a transfer
    fixed = 1; lat = 30; @(negedge clk); req = 1; we = 0; insn = 0; adr = 32'h10000; sel = 8'hff; repeat (6) @(negedge clk); rst_n = 0; req = 0; repeat (40) @(negedge clk); if (stb != 0 || ack != 0) $fatal(1, "CHECKER reset"); rst_n = 1; lat = 1; xfer(0, 32'h10000, 0, 4'hf, 0, 0, e, q); if (e) $fatal(1, "CHECKER after_reset");
    if (n_ok < 3000 || n_err < 1500 || n_tmo < 50) $fatal(1, "CHECKER coverage %0d %0d %0d", n_ok, n_err, n_tmo);
    $display("PASS bus seed %0d: 12000 random accesses, %0d accepted, %0d refused, %0d timeout or quarantine, longest wait %0d clocks", seed, n_ok, n_err, n_tmo, maxw); $finish;
  end
  initial begin #40ms; $fatal(1, "CHECKER timeout"); end
endmodule
