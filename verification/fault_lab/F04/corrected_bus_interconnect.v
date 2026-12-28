// ============================================================================
// bus_interconnect.v : registered Wishbone B4 Classic fabric, 2 masters, 14 slaves.
// Every request takes the same path:  IDLE (choose) -> CHECK (legal?) -> ISSUE -> ACCESS (slave) -> reply.
// All checks finish BEFORE the slave sees a strobe, so a refused access has no side effect.
// TMO clocks after the strobe rises without an answer, the master gets an error. If ACK arrives in
// that very clock, ACK wins. The silent slave is then quarantined: its next accesses fail at once,
// until its late answer is swallowed or software clears the bit. So a stale answer can never be
// mistaken for the answer to a newer request. The fabric never repeats a write.
// ============================================================================
`default_nettype none
module bus_interconnect #(parameter TMO = 64, parameter NS = 14)(
  input  wire clk, input wire rst_n,
  // masters: 0 = CPU, 1 = DMA. Hold all signals while req is high, until ack.
  input  wire [1:0] m_req, input wire [1:0] m_we, input wire [1:0] m_insn,
  input  wire [63:0] m_adr, input wire [63:0] m_dat, input wire [7:0] m_sel,
  output reg  [1:0] m_ack, output reg m_err, output reg [31:0] m_rdt,
  // slaves
  output reg  [NS-1:0] s_stb, output reg s_we, output reg [31:0] s_adr, output reg [31:0] s_dat, output reg [3:0] s_sel,
  input  wire [NS-1:0] s_ack, input wire [NS-1:0] s_err, input wire [NS*32-1:0] s_rdt,
  output wire busy,
  // diagnostics
  output reg  [31:0] e_adr, output reg e_valid, output reg e_mst, output reg e_we, output reg [2:0] e_cause,
  input  wire e_clr, output reg [NS-1:0] quar, input wire [NS-1:0] q_clr);
  localparam IDLE = 3'd0, CHECK = 3'd1, ISSUE = 3'd4, ACCESS = 3'd2, DONE = 3'd3;
  localparam E_NONE=3'd0, E_MAP=3'd1, E_MASK=3'd2, E_PERM=3'd3, E_SLV=3'd4, E_TMO=3'd5, E_QUAR=3'd6;
  reg [NS-1:0] hit_q; reg [31:0] adr_q; reg [2:0] cause_q;    // the verdict is stored: decoding gets a clock of its own
  reg [2:0] st; reg last, own, insn; reg [6:0] cnt;
  assign busy = (st != IDLE) | (|m_req);
  // round robin: the master that went last loses a tie
  wire pick = (m_req == 2'b11) ? ~last : m_req[1];

  // ---- address decode on the registered request
  wire rom  = (s_adr[31:13] == 19'd0);                    // 0x00000000 - 0x00001FFF
  wire ram  = (s_adr[31:15] == 17'd2);                    // 0x00010000 - 0x00017FFF
  wire regs = (s_adr[31:16] == 16'h1000) && (s_adr[15:12] < 4'd12);
  wire csr_exists, csr_ok;
  csr_access u_acc(.blk(s_adr[15:12]), .off({s_adr[11:2], 2'b00}), .we(s_we), .exists(csr_exists), .ok(csr_ok));
  // The three legacy names are translated here, so there is only one copy of the hardware state.
  wire [31:0] adr_x = (s_adr[31:2] == 30'h04000004) ? 32'h1000_7000 :   // 0x10000010 -> GPIO.OUT
                      (s_adr[31:2] == 30'h04000005) ? 32'h1000_4000 :   // 0x10000014 -> UART.TXDATA
                      (s_adr[31:2] == 30'h04000006) ? 32'h1000_400C :   // 0x10000018 -> UART.TX_READY
                      s_adr;
  reg [NS-1:0] hit;
  always @* begin
    hit = {NS{1'b0}};
    if (rom) hit[0] = 1'b1;
    else if (ram) hit[1] = 1'b1;
    else if (regs) hit[4'd2 + adr_x[15:12]] = 1'b1;
  end
  wire mask_ok = (s_sel == 4'hf) && (s_adr[1:0] == 2'd0) ||
                 (rom | ram) && !insn && (s_adr[1:0] == 2'd0) && (s_sel == 4'h1 || s_sel == 4'h2 || s_sel == 4'h4 || s_sel == 4'h8 || s_sel == 4'h3 || s_sel == 4'hc);
  reg [2:0] cause;
  always @* begin
    cause = E_NONE;
    if (!(rom | ram | (regs & csr_exists)))           cause = E_MAP;
    else if (!mask_ok)                                cause = E_MASK;
    else if (rom & s_we)                              cause = E_PERM;
    else if (regs & (insn | own | ~csr_ok))           cause = E_PERM;   // no fetch, no DMA in registers
    else if (|(hit & quar))                           cause = E_QUAR;
  end
  wire acked = |(s_ack & s_stb);
  wire serr  = |(s_err & s_stb);
  reg [31:0] rmux; integer k;
  always @* begin rmux = 32'd0; for (k = 0; k < NS; k = k + 1) if (s_stb[k]) rmux = rmux | s_rdt[k*32 +: 32]; end

  // one place that finishes a transaction
  reg fin; reg [2:0] fcause;
  always @* begin
    fin = 1'b0; fcause = E_NONE;
    if (st == ISSUE) begin fin = (cause_q != E_NONE); fcause = cause_q; end
    else if (st == ACCESS) begin
      if (acked) begin fin = 1'b1; fcause = serr ? E_SLV : E_NONE; end
      else if (cnt == TMO[6:0] - 7'd1) begin fin = 1'b1; fcause = E_TMO; end
    end
  end
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      st <= IDLE; last <= 1'b1; own <= 1'b0; insn <= 1'b0; cnt <= 7'd0; m_ack <= 2'b00; m_err <= 1'b0; m_rdt <= 32'd0;
      s_stb <= {NS{1'b0}}; s_we <= 1'b0; s_adr <= 32'd0; s_dat <= 32'd0; s_sel <= 4'd0;
      e_adr <= 32'd0; e_valid <= 1'b0; e_mst <= 1'b0; e_we <= 1'b0; e_cause <= 3'd0; quar <= {NS{1'b0}};
      hit_q <= {NS{1'b0}}; adr_q <= 32'd0; cause_q <= 3'd0;
    end else begin
      m_ack <= 2'b00;
      quar  <= quar & ~q_clr & ~(s_ack & ~s_stb);       // a late answer ends the quarantine
      if (e_clr) e_valid <= 1'b0;
      case (st)
        IDLE: if (|m_req) begin
          own <= pick; last <= pick; insn <= m_insn[pick]; s_we <= m_we[pick];
          s_adr <= pick ? m_adr[63:32] : m_adr[31:0]; s_dat <= pick ? m_dat[63:32] : m_dat[31:0];
          s_sel <= pick ? m_sel[7:4] : m_sel[3:0]; st <= CHECK;
        end
        CHECK: begin hit_q <= hit; adr_q <= adr_x; cause_q <= cause; st <= ISSUE; end
        ISSUE: if (!fin) begin s_stb <= hit_q; s_adr <= adr_q; cnt <= 7'd0; st <= ACCESS; end
        ACCESS: if (!fin) cnt <= cnt + 7'd1;
        DONE: st <= IDLE;                                // the master drops req in this clock
        default: st <= IDLE;
      endcase
      if (fin) begin
        st <= DONE; s_stb <= {NS{1'b0}}; m_ack[own] <= 1'b1; m_err <= (fcause != E_NONE);
        m_rdt <= (fcause == E_NONE) ? rmux : 32'd0;
        // A new timeout adds one bit. It must not forget releases that happen in the same clock (review finding R2-01).
        if (fcause == E_TMO) quar <= (quar & ~q_clr & ~(s_ack & ~s_stb)) | s_stb;
        if (fcause != E_NONE && (!e_valid || e_clr)) begin
          e_valid <= 1'b1; e_adr <= s_adr; e_mst <= own; e_we <= s_we; e_cause <= fcause;
        end
      end
    end
endmodule

// Wishbone slave port for register blocks: turns a held strobe into exactly one access.
module wb_csr_port(input wire clk, input wire rst_n, input wire stb, output reg ack, output reg err, output reg [31:0] rdt,
                   output wire sel, input wire [31:0] q, input wire bad);
  assign sel = stb & ~ack;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin ack <= 1'b0; err <= 1'b0; rdt <= 32'd0; end
    else begin ack <= sel; err <= sel & bad; if (sel) rdt <= q; end
endmodule
`default_nettype wire
