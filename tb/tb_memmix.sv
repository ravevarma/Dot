// tb_memmix.sv : random CPU accesses, the real DMA and MBIST all fight for the real SRAM through the real fabric.
// A shadow memory is updated from the ACCEPTED accesses. Then MBIST must find each planted type of memory fault.
`timescale 1ns/1ps
module tb_memmix; reg clk = 0, rst_n = 0; always #5 clk = ~clk; localparam NS = 14; reg req = 0, we = 0; reg [31:0] ad = 0, wd = 0; reg [3:0] be = 0; wire [1:0] ma; wire me; wire [31:0] mr; wire dq_, dw; wire [31:0] da, dd; wire [NS-1:0] stb, sack, serr; wire swe; wire [31:0] sa, sd; wire [3:0] ss; wire [NS*32-1:0] sr;
  bus_interconnect u_b(.clk(clk), .rst_n(rst_n), .m_req({dq_, req}), .m_we({dw, we}), .m_insn(2'b0), .m_adr({da, ad}), .m_dat({dd, wd}), .m_sel({4'hf, be}), .m_ack(ma), .m_err(me), .m_rdt(mr), .s_stb(stb), .s_we(swe), .s_adr(sa), .s_dat(sd), .s_sel(ss), .s_ack(sack), .s_err(serr), .s_rdt(sr), .busy(), .e_adr(), .e_valid(), .e_mst(), .e_we(), .e_cause(), .e_clr(1'b0), .quar(), .q_clr(14'b0));
  reg go = 0; wire on, busy, done, fail, en, w; wire [12:0] fa, ba; wire [31:0] bd, bq; assign sack[NS-1:2] = 0, serr[NS-1:2] = 0, serr[0] = 0, sr[NS*32-1:64] = 0;
  boot_rom u_r(.clk(clk), .rst_n(rst_n), .stb(stb[0]), .adr(sa[12:2]), .ack(sack[0]), .rdt(sr[31:0]));
  sram_wrapper u_s(.clk(clk), .rst_n(rst_n), .stb(stb[1]), .we(swe), .adr(sa[14:0]), .dat(sd), .sel(ss), .ack(sack[1]), .err(serr[1]), .rdt(sr[63:32]), .bist_on(on), .bist_en(en), .bist_we(w), .bist_a(ba), .bist_d(bd), .bist_q(bq));
  mbist u_m(.clk(clk), .rst_n(rst_n), .start(go), .on(on), .busy(busy), .done(done), .fail(fail), .fail_a(fa), .en(en), .we(w), .a(ba), .d(bd), .q(bq));
  reg ds = 0; reg [11:0] dra = 0; reg [31:0] drd = 0; wire [31:0] dst; wire act; dma u_d(.clk(clk), .rst_n(rst_n), .sel(ds), .we(1'b1), .a(dra), .d(drd), .q(dst), .bad(), .irq(), .active(act), .m_req(dq_), .m_we(dw), .m_adr(da), .m_dat(dd), .m_ack(ma[1]), .m_err(me), .m_rdt(mr));
  reg [31:0] sh [0:8191]; reg [31:0] rom [0:2047]; integer i, k, seed, reads = 0, refused = 0, dmas = 0, derr = 0, kind = 0; reg known = 0; reg [31:0] x; reg [12:0] v, g; reg vb; integer b, pick;
  function [31:0] mem(input [12:0] a); case (a[12:11]) 0: mem = u_s.g_bank[0].u_ram.mem[a[10:0]]; 1: mem = u_s.g_bank[1].u_ram.mem[a[10:0]]; 2: mem = u_s.g_bank[2].u_ram.mem[a[10:0]]; 3: mem = u_s.g_bank[3].u_ram.mem[a[10:0]]; endcase endfunction
  // shadow: one place, updated by what the masters were TOLD happened
  task cpu; begin @(negedge clk); req = 1; we = $urandom; pick = $urandom % 3; case (pick) 0: be = 4'hf; 1: be = $urandom % 2 ? 4'h3 : 4'hc; 2: be = 1 << ($urandom % 4); endcase ad = 32'h10000 + (($urandom % 4) * 32'h2000 + ($urandom % 64) * 4); if ($urandom % 16 == 0) begin ad = ($urandom % 2048) * 4; we = 0; end wd = $urandom;
      do @(negedge clk); while (!ma[0]); if (me) begin refused++; if (!on && !busy) begin if (!hadb) $fatal(1, "CHECKER refused without self-test"); end end else if (we) begin if (!hadb) for (i = 0; i < 4; i++) if (be[i]) sh[ad[14:2]][8*i +: 8] = wd[8*i +: 8]; end
      else if (known && !hadb) begin reads++; x = ad[16] ? sh[ad[14:2]] : rom[ad[12:2]]; if (mr !== x) $fatal(1, "CHECKER read %h got %h want %h", ad, mr, x); end
      req = 0; repeat ($urandom % 4) @(negedge clk); end endtask
  reg hadb = 0; always @(posedge clk) if (busy) hadb <= 1;
  always @(negedge clk) if (ma[1] && !me && !hadb) begin if (dw) sh[da[14:2]] = dd; else begin x = da[16] ? sh[da[14:2]] : rom[da[12:2]]; if (known && mr !== x) $fatal(1, "CHECKER dma read %h", da); end end
  task dr(input [11:0] a, input [31:0] d); begin @(negedge clk); ds = 1; dra = a; drd = d; @(negedge clk); ds = 0; dra = 12'h010; end endtask
  task dgo; begin dr(0, $urandom % 4 ? 32'h10000 + ($urandom % 4) * 32'h2000 + ($urandom % 32) * 4 : ($urandom % 1024) * 4); dr(4, 32'h10000 + ($urandom % 4) * 32'h2000 + ($urandom % 32) * 4); dr(8, ($urandom % 32 + 1) * 4); dr(12'h10, 6); dr(12'hC, 1); dmas++; wait (!act); repeat (2) @(negedge clk); if (dst[6:4] == 4 || dst[6:4] == 5) begin derr++; if (!hadb) $fatal(1, "CHECKER dma error without self-test"); end end endtask
  task sync; begin for (k = 0; k < 8192; k++) sh[k] = mem(k[12:0]); hadb = 0; known = 1; end endtask
  // planted faults
  always @(posedge clk) if (kind != 0) begin #1; case (kind)
      1, 2: put(v, b, kind == 1);                                                     // stuck cell
      default: ; endcase end
  task put(input [12:0] a, input integer q, input val); case (a[12:11]) 0: u_s.g_bank[0].u_ram.mem[a[10:0]][q] = val; 1: u_s.g_bank[1].u_ram.mem[a[10:0]][q] = val; 2: u_s.g_bank[2].u_ram.mem[a[10:0]][q] = val; 3: u_s.g_bank[3].u_ram.mem[a[10:0]][q] = val; endcase endtask
  reg pv = 0, pg = 0; reg [31:0] mv, mg; always @(negedge clk) if (kind >= 3) begin mv = mem(v); mg = mem(g); if (kind == 3 && !pv && mv[b]) begin put(v, b, 0); mv[b] = 0; end        // cell cannot go 0 -> 1
      if (kind == 4 && pv && !mv[b]) begin put(v, b, 1); mv[b] = 1; end if (kind == 5 && !pg && mg[b]) begin put(v, b, ~mv[b]); mv[b] = ~mv[b]; end if (kind == 6 && pg && !mg[b]) begin put(v, b, ~mv[b]); mv[b] = ~mv[b]; end   // aggressor edge flips the victim
      pv = mv[b]; pg = mg[b]; end
  initial begin if (!$value$plusargs("seed=%d", seed)) seed = 1; i = $urandom(seed); $readmemh("build/rom.hex", rom);
    repeat (4) @(negedge clk); rst_n = 1; for (k = 0; k < 8192; k++) begin x = $urandom; for (i = 0; i < 32; i++) put(k[12:0], i, x[i]); end sync;
    fork begin repeat (12000) cpu; end begin repeat (150) dgo; end join sync_check;
    // self-test starts at a random moment of heavy traffic, several times. The traffic must not disturb its verdict.
    for (int r = 0; r < 2; r++) begin fork begin repeat (60000) cpu; end begin repeat (40 + $urandom % 40) @(negedge clk); go = 1; @(negedge clk); go = 0; end begin repeat (60) dgo; end join wait (!busy); if (!done || fail) $fatal(1, "CHECKER traffic disturbed the self-test"); wait (!act); sync; repeat (300) cpu; sync_check; end
    if (refused < 1000 || derr < 1) $fatal(1, "CHECKER coverage"); $display("PASS memory mix: %0d reads checked, %0d DMA runs, %0d refused during self-test, %0d DMA stops", reads, dmas, refused, derr);
    if ($test$plusargs("faults")) for (int r = 1; r <= 6; r++) for (int z = 0; z < 2; z++) begin v = $urandom; g = z ? v + 1 : v - 13'($urandom % 5000 + 1); b = $urandom % 32; pv = mem(v) >> b; pg = mem(g) >> b; kind = r; @(negedge clk); go = 1; @(negedge clk); go = 0; wait (busy); wait (!busy); kind = 0; $display("%s fault kind %0d cell %h.%0d other %h: reported at %h", fail ? "found" : "MISSED", r, v, b, g, fa); if (!fail) $fatal(1, "CHECKER mbist missed kind %0d", r); end
    $finish; end
  task sync_check; begin repeat (4) @(negedge clk); for (k = 0; k < 8192; k++) if (mem(k[12:0]) !== sh[k]) $fatal(1, "CHECKER memory %h is %h want %h", k, mem(k[12:0]), sh[k]); end endtask
endmodule
