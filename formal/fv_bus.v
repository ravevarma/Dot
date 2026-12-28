// fv_bus.v : properties of the fabric, for ANY behaviour of 2 masters and 14 slaves.
// Environment assumptions (all listed): masters hold a request until ack and then drop it for one clock.
module fv_bus(input clk, input [1:0] rq, input [1:0] we, insn, input [63:0] adr, dat, input [7:0] sel, input [13:0] sack, serr, input eclr, input [13:0] qclr);
  reg [3:0] boot = 0; always @(posedge clk) if (!(&boot)) boot <= boot + 1; wire rst_n = boot > 1;
  localparam T = 5; wire [1:0] ack; wire err; wire [31:0] rdt; wire [13:0] stb; wire swe; wire [31:0] sadr, sdat, ea; wire [3:0] ssel; wire busy, ev, em, ew; wire [2:0] ec; wire [13:0] quar;
  bus_interconnect #(.TMO(T)) d(.clk(clk), .rst_n(rst_n), .m_req(rq), .m_we(we), .m_insn(insn), .m_adr(adr), .m_dat(dat), .m_sel(sel), .m_ack(ack), .m_err(err), .m_rdt(rdt), .s_stb(stb), .s_we(swe), .s_adr(sadr), .s_dat(sdat), .s_sel(ssel),
    .s_ack(sack), .s_err(serr), .s_rdt(448'b0), .busy(busy), .e_adr(ea), .e_valid(ev), .e_mst(em), .e_we(ew), .e_cause(ec), .e_clr(eclr), .quar(quar), .q_clr(qclr));
  reg [1:0] prq = 0, pack = 0, pwe = 0, pin = 0; reg [63:0] pa = 0, pd = 0; reg [7:0] ps = 0; reg [13:0] pstb = 0; reg [5:0] w0 = 0, w1 = 0; reg pv = 0; reg [13:0] late = 0; always @(posedge clk) late <= rst_n ? (sack & ~stb) : 14'd0; reg [7:0] stbs = 0;
  genvar g; generate for (g = 0; g < 2; g = g + 1) begin : env always @(posedge clk) if (pv && rst_n) begin
      if (prq[g] && !pack[g]) assume(rq[g] && we[g] == pwe[g] && insn[g] == pin[g] && adr[32*g+:32] == pa[32*g+:32] && dat[32*g+:32] == pd[32*g+:32] && sel[4*g+:4] == ps[4*g+:4]);
      if (pack[g]) assume(!rq[g]); end end endgenerate
  always @(posedge clk) begin if (!rst_n) assume(rq == 0); pv <= rst_n; prq <= rq; pack <= ack; pwe <= we; pin <= insn; pa <= adr; pd <= dat; ps <= sel; pstb <= stb;
    if (!rst_n || !rq[0] || ack[0]) w0 <= 0; else w0 <= w0 + 1; if (!rst_n || !rq[1] || ack[1]) w1 <= 0; else w1 <= w1 + 1; stbs <= (stb == 0) ? 0 : stbs + 1; end
  localparam LIM = 2 * (T + 5);
  always @(posedge clk) if (rst_n && pv) begin
    assert ((stb & (stb - 1)) == 0);                          // P1 one slave at a time
    assert (ack != 2'b11); assert ((ack & ~rq) == 0);          // P2 one answer, only to a master that asked
    assert (stb == 0 || pstb == 0 || stb == pstb);             // P3 a strobe never jumps between slaves
    assert (!(|(stb & quar)));                                 // P4 a quarantined slave is never addressed
    if (stb[0]) assert (!swe); if (|stb[13:2]) assert (ssel == 4'hf && sadr[1:0] == 0);   // P5 ROM read only, registers full words
    if (stb[0]) assert (sadr < 32'h2000); if (stb[1]) assert (sadr >= 32'h10000 && sadr < 32'h18000); if (|stb[13:2]) assert (sadr >= 32'h10000000 && sadr < 32'h1000C000);
    assert (w0 <= LIM); assert (w1 <= LIM);                    // P6 bounded wait: this is liveness with a number
    assert ((quar & late) == 0);                               // P8 a late answer ALWAYS ends the quarantine, whatever else happens (R2-01)
    assert (stbs <= T);                                        // P7 timeout is never late
  end
endmodule
