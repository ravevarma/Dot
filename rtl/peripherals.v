// peripherals.v : uart, spi, i2c, gpio, timer, intc, pmu. Port "sel" lasts exactly one clock per access.
`default_nettype none
module fifo8(input wire clk, input wire rst_n, input wire push, input wire pop, input wire [7:0] d, output wire [7:0] q, output wire empty, output wire full);
  reg [7:0] m [0:7]; reg [3:0] w, r;
  assign empty = (w == r); assign full = (w == {~r[3], r[2:0]}); assign q = m[r[2:0]];
  always @(posedge clk) if (push && !full) m[w[2:0]] <= d;
  always @(posedge clk or negedge rst_n) if (!rst_n) begin w <= 0; r <= 0; end
    else begin if (push && !full) w <= w + 4'd1; if (pop && !empty) r <= r + 4'd1; end
endmodule

module uart(input wire clk, input wire rst_n, input wire sel, input wire we, input wire [11:0] a, input wire [31:0] d, output reg [31:0] q, output wire bad,
  output wire irq_rx, output wire irq_tx, output reg tx, input wire rx);
  reg [15:0] div; reg [1:0] ie; reg over, frame;
  wire [15:0] dv = (div < 16'd4) ? 16'd4 : div;
  wire [7:0] tq, rq; wire te, tf, re, rf; reg tpop, rpush; reg [7:0] rsh;
  wire tpush = sel & we & (a == 12'h000);
  assign bad = tpush & tf;                                  // a full FIFO refuses, it never drops silently
  fifo8 u_tf(.clk(clk), .rst_n(rst_n), .push(tpush), .pop(tpop), .d(d[7:0]), .q(tq), .empty(te), .full(tf));
  fifo8 u_rf(.clk(clk), .rst_n(rst_n), .push(rpush), .pop(sel & ~we & (a == 12'h004)), .d(rsh), .q(rq), .empty(re), .full(rf));
  reg [8:0] tsh; reg [3:0] tn; reg [15:0] tc;
  always @* tpop = (tn == 0) & ~te;
  always @(posedge clk or negedge rst_n) if (!rst_n) begin tx <= 1; tsh <= 9'h1ff; tn <= 0; tc <= 0; end
    else if (tn == 0) begin if (!te) begin tx <= 0; tsh <= {1'b1, tq}; tn <= 4'd10; tc <= dv - 16'd1; end end
    else if (tc != 0) tc <= tc - 16'd1;
    else begin tn <= tn - 4'd1; tc <= dv - 16'd1; if (tn != 1) begin {tsh, tx} <= {1'b1, tsh}; end end
  wire rs; reg [3:0] rn; reg [15:0] rc; reg idle_seen;
  // the line idles high, so it is inverted around the synchroniser that resets to 0
  wire rxi; tech_sync2 u_rx(.clk(clk), .rst_n(rst_n), .d(~rx), .q(rxi)); assign rs = ~rxi;
  always @(posedge clk or negedge rst_n) if (!rst_n) begin rn <= 0; rc <= 0; rsh <= 0; rpush <= 0; over <= 0; frame <= 0; idle_seen <= 0; end
    else begin
      rpush <= 0;
      if (sel && we && a == 12'h018) begin if (d[0]) over <= 0; if (d[1]) frame <= 0; end
      if (rs) idle_seen <= 1;                                // a line stuck low is one framing error, not many
      if (rn == 0) begin if (!rs && idle_seen) begin rn <= 4'd10; rc <= {1'b0, dv[15:1]} - 16'd1; end end   // minus the synchroniser delay: the middle of the bit also at DIV 4 (R3-03)
      else if (rc != 0) rc <= rc - 16'd1;
      else begin
        rc <= dv - 16'd1; rn <= rn - 4'd1;
        if (rn == 4'd10) begin if (rs) rn <= 0; end          // glitch, not a start bit
        else if (rn != 4'd1) rsh <= {rs, rsh[7:1]};
        else if (!rs) begin frame <= 1; idle_seen <= 0; end
        else if (rf) over <= 1;
        else rpush <= 1;
      end
    end
  always @(posedge clk or negedge rst_n) if (!rst_n) begin div <= 16'd434; ie <= 0; end
    else if (sel && we) begin if (a == 12'h010) div <= d[15:0]; if (a == 12'h014) ie <= d[1:0]; end
  assign irq_rx = ie[0] & ~re; assign irq_tx = ie[1] & te;
  always @* case (a)
    12'h004: q = re ? 32'h8000_0000 : {24'b0, rq};
    12'h008: q = {27'b0, frame, over, ~re, te & (tn == 0), ~tf};
    12'h00C: q = {31'b0, ~tf};
    12'h010: q = {16'b0, div}; 12'h014: q = {30'b0, ie}; default: q = 32'd0;
  endcase
endmodule

module spi(input wire clk, input wire rst_n, input wire sel, input wire we, input wire [11:0] a, input wire [31:0] d, output reg [31:0] q, output wire bad,
  output wire irq, output reg sck, output wire cs_n, output reg mosi, input wire miso);
  reg [11:0] ctl; reg busy, done; reg [7:0] sh, txs, rxd, c; reg [4:0] e; wire mi;
  wire [7:0] div = (ctl[7:0] == 8'd0) ? 8'd1 : ctl[7:0]; wire cpol = ctl[8], cpha = ctl[9];
  assign cs_n = ~ctl[10]; assign irq = ctl[11] & done;
  assign bad = sel & we & busy & (a == 12'h000 || a == 12'h008);
  // miso is launched by OUR sck. It takes two clocks to synchronise, so SCK is at most clk/4: DIV 0 acts as 1.
  tech_sync2 u_mi(.clk(clk), .rst_n(rst_n), .d(miso), .q(mi));
  reg [2:0] smp;                                             // sample 2 clocks after the sampling edge
  wire edge_now = busy && (c == 0) && (e != 0);
  wire lead = ~e[0];                                         // e counts 16..1, even = leading edge
  wire do_smp = edge_now & (lead ^ cpha);
  always @(posedge clk or negedge rst_n) if (!rst_n) begin ctl <= 12'h003; busy <= 0; done <= 0; sh <= 0; txs <= 0; rxd <= 0; c <= 0; e <= 0; sck <= 0; mosi <= 0; smp <= 0; end
    else begin
      smp <= {smp[1:0], do_smp};
      if (smp[1]) sh <= {sh[6:0], mi};
      if (sel && we && a == 12'h00C && d[1]) done <= 0;
      if (sel && we && a == 12'h008 && !busy) begin ctl <= d[11:0]; sck <= d[8]; end
      if (sel && we && a == 12'h000 && !busy) begin busy <= 1; e <= 5'd16; c <= div; if (!cpha) begin mosi <= d[7]; txs <= {d[6:0], 1'b0}; end else txs <= d[7:0]; end
      else if (busy) begin
        if (c != 0) c <= c - 8'd1;
        else begin
          c <= div;
          if (e != 0) begin
            sck <= ~sck; e <= e - 5'd1;
            if (!(lead ^ cpha) && !(e == 5'd1 && !cpha)) begin mosi <= txs[7]; txs <= {txs[6:0], 1'b0}; end
          end else if (smp == 0) begin busy <= 0; done <= 1; rxd <= sh; sck <= cpol; end
        end
      end
    end
  always @* case (a)
    12'h004: q = {24'b0, rxd}; 12'h008: q = {20'b0, ctl}; 12'h00C: q = {30'b0, done, busy}; default: q = 32'd0;
  endcase
endmodule

// Pins are never driven high: oe = 1 pulls the wire low, oe = 0 lets the resistor lift it.
module i2c(input wire clk, input wire rst_n, input wire sel, input wire we, input wire [11:0] a, input wire [31:0] d, output reg [31:0] q, output wire bad,
  output wire irq, output reg scl_oe, output reg sda_oe, input wire scl_i, input wire sda_i);
  reg [15:0] div, tmo, c, t; reg ie, busy, done, nack, tout; reg [7:0] rxd; reg [11:0] cmd; reg [8:0] sh; reg [3:0] n; reg [1:0] ph; reg [2:0] s;
  localparam START=3'd0, BITS=3'd1, STOP=3'd2, FIN=3'd3;
  wire scl, sda; wire sclx, sdax;
  tech_sync2 u_c(.clk(clk), .rst_n(rst_n), .d(~scl_i), .q(sclx)); tech_sync2 u_d(.clk(clk), .rst_n(rst_n), .d(~sda_i), .q(sdax));
  assign scl = ~sclx; assign sda = ~sdax;
  assign irq = ie & done; assign bad = sel & we & (a == 12'h000) & busy;
  // waiting for a wire that should be high: SCL after release (stretching), SDA before START and after STOP
  wire need_scl = (ph == 2'd2) || (s == START && ph == 2'd1);
  wire need_sda = (s == START && ph == 2'd1);
  wire hold = (need_scl & ~scl) | (need_sda & ~sda);
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin div<=16'd124; tmo<=16'd4095; c<=0; t<=0; ie<=0; busy<=0; done<=0; nack<=0; tout<=0; rxd<=0; cmd<=0; sh<=0; n<=0; ph<=0; s<=FIN; scl_oe<=0; sda_oe<=0; end
    else begin
      if (sel && we) case (a)
        12'h004: begin if (d[1]) done <= 0; if (d[3]) tout <= 0; end
        12'h00C: div <= d[15:0]; 12'h010: tmo <= d[15:0]; 12'h014: ie <= d[0]; default: ;
      endcase
      if (sel && we && a == 12'h000 && !busy) begin
        busy <= 1; done <= 0; nack <= 0; cmd <= d[11:0]; ph <= 0; c <= div; t <= 0; n <= 4'd9;
        sh <= d[10] ? {8'hff, d[11]} : {d[7:0], 1'b1}; s <= d[8] ? START : BITS;
      end else if (busy) begin
        if (c != 0) c <= c - 16'd1;
        else if (hold) begin
          c <= div; t <= t + 16'd1;
          if (t >= tmo) begin tout <= 1; done <= 1; busy <= 0; scl_oe <= 0; sda_oe <= 0; s <= FIN; end
        end else begin
          c <= div; t <= 0; ph <= ph + 2'd1;
          case (s)
            START: case (ph) 2'd0: begin sda_oe <= 0; scl_oe <= 0; end 2'd1: ; 2'd2: sda_oe <= 1; 2'd3: begin scl_oe <= 1; s <= BITS; end endcase
            BITS: case (ph)
              2'd0: sda_oe <= ~sh[8];
              2'd1: scl_oe <= 0;
              2'd2: ;
              2'd3: begin
                scl_oe <= 1; sh <= {sh[7:0], sda}; n <= n - 4'd1;
                if (n == 1) begin nack <= ~cmd[10] & sda; if (cmd[10]) rxd <= sh[7:0]; s <= cmd[9] ? STOP : FIN; end
              end endcase
            STOP: case (ph) 2'd0: sda_oe <= 1; 2'd1: scl_oe <= 0; 2'd2: ; 2'd3: begin sda_oe <= 0; s <= FIN; end endcase
            default: begin busy <= 0; done <= 1; end
          endcase
        end
      end
    end
  always @* case (a)
    12'h004: q = {28'b0, tout, nack, done, busy}; 12'h008: q = {24'b0, rxd}; 12'h00C: q = {16'b0, div}; 12'h010: q = {16'b0, tmo}; 12'h014: q = {31'b0, ie}; default: q = 32'd0;
  endcase
endmodule

module gpio(input wire clk, input wire rst_n, input wire sel, input wire we, input wire [11:0] a, input wire [31:0] d, output reg [31:0] q,
  output wire irq, output reg [7:0] po, output reg [7:0] oe, input wire [7:0] pi);
  wire [7:0] s; reg [7:0] p, re, fe, pend;
  genvar i; generate for (i = 0; i < 8; i = i + 1) begin : g_s tech_sync2 u(.clk(clk), .rst_n(rst_n), .d(pi[i]), .q(s[i])); end endgenerate
  assign irq = |pend;
  wire [7:0] clr = (sel && we && a == 12'h014) ? d[7:0] : 8'd0;
  always @(posedge clk or negedge rst_n) if (!rst_n) begin po <= 0; oe <= 0; p <= 0; re <= 0; fe <= 0; pend <= 0; end
    else begin
      p <= s; pend <= (pend & ~clr) | (s & ~p & re) | (~s & p & fe);
      if (sel && we) case (a) 12'h000: po <= d[7:0]; 12'h004: oe <= d[7:0]; 12'h00C: re <= d[7:0]; 12'h010: fe <= d[7:0]; default: ; endcase
    end
  always @* case (a) 12'h000: q = {24'b0, po}; 12'h004: q = {24'b0, oe}; 12'h008: q = {24'b0, s}; 12'h00C: q = {24'b0, re}; 12'h010: q = {24'b0, fe}; 12'h014: q = {24'b0, pend}; default: q = 32'd0; endcase
endmodule

module timer(input wire clk, input wire rst_n, input wire sel, input wire we, input wire [11:0] a, input wire [31:0] d, output reg [31:0] q, output reg irq, output reg [63:0] now);
  reg [63:0] cmp; reg [15:0] pre, pc; reg en;
  // lo_full = "the low half is all ones", stored one clock ahead, so the high half never waits for a 64-bit carry.
  reg lo_full; wire w_now = sel && we && (a == 12'h000 || a == 12'h004); wire tick = en && (pc >= pre);
  always @(posedge clk or negedge rst_n) if (!rst_n) begin now <= 0; cmp <= ~64'd0; pre <= 16'd49; pc <= 0; en <= 1; irq <= 0; lo_full <= 0; end
    else begin
      irq <= (now >= cmp);
      // A write to either half replaces the whole tick of that clock, else the carry would change the other half (R3-04).
      if (en) pc <= tick ? 16'd0 : pc + 16'd1;
      if (tick && !w_now) begin now[31:0] <= now[31:0] + 32'd1; lo_full <= (now[31:0] == 32'hFFFF_FFFE); if (lo_full) now[63:32] <= now[63:32] + 32'd1; end
      if (sel && we) case (a) 12'h000: begin now[31:0] <= d; lo_full <= &d; end 12'h004: now[63:32] <= d; 12'h008: cmp[31:0] <= d; 12'h00C: cmp[63:32] <= d; 12'h010: pre <= d[15:0]; 12'h014: en <= d[0]; default: ; endcase
    end
  always @* case (a) 12'h000: q = now[31:0]; 12'h004: q = now[63:32]; 12'h008: q = cmp[31:0]; 12'h00C: q = cmp[63:32]; 12'h010: q = {16'b0, pre}; 12'h014: q = {31'b0, en}; default: q = 32'd0; endcase
endmodule

module intc(input wire clk, input wire rst_n, input wire sel, input wire we, input wire [11:0] a, input wire [31:0] d, output reg [31:0] q,
  input wire [8:1] src, output wire [8:1] pend, output reg irq);
  reg [8:1] en, serv; reg edge7; reg [31:0] prio; reg [2:0] th;
  assign pend = {src[8], edge7, src[6:1]};
  // Knock-out tournament: 8 -> 4 -> 2 -> 1. Three comparisons deep instead of eight in a row (the first version
  // was a loop and needed 33 ns in the 180 nm study). On a tie the lower number wins. The winner is registered.
  function [6:0] duel(input [6:0] x, input [6:0] y); duel = (y[6:4] > x[6:4]) ? y : x; endfunction     // {priority, number}
  wire [6:0] p [1:15] /* verilator split_var */;   // a tree, not a loop: tell the simulator to look at each element
  genvar g; generate
    for (g = 1; g <= 8; g = g + 1) begin : g_in assign p[g+7] = (pend[g] && en[g] && !serv[g]) ? {prio[(g-1)*4 +: 3], g[3:0]} : 7'd0; end
    for (g = 1; g <= 7; g = g + 1) begin : g_duel assign p[g] = duel(p[2*g], p[2*g+1]); end
  endgenerate
  reg [6:0] win; wire [2:0] best = win[6:4];
  // One clock has passed since the choice. If the source went away meanwhile, the claim honestly answers "none".
  wire still = (win[3:0] != 0) && pend[win[3:0]] && en[win[3:0]] && !serv[win[3:0]];
  wire [3:0] id = (best != 0 && still) ? win[3:0] : 4'd0;
  wire claim = sel & ~we & (a == 12'h010);
  always @(posedge clk or negedge rst_n) if (!rst_n) begin en <= 0; serv <= 0; edge7 <= 0; prio <= 32'h1111_1111; th <= 0; irq <= 0; win <= 0; end
    else begin
      win <= p[1];
      irq <= (id != 0) & (best > th) & ~claim;
      if (claim && id != 0) serv[id] <= 1'b1;
      if (sel && we) case (a) 12'h000: if (d[7]) edge7 <= 0; 12'h004: en <= d[8:1]; 12'h008: prio <= d & 32'h7777_7777; 12'h00C: th <= d[2:0];
        12'h014: if (d[3:0] >= 1 && d[3:0] <= 8) serv[d[3:0]] <= 1'b0; default: ; endcase
      if (src[7]) edge7 <= 1'b1;                               // a new event beats the clear
    end
  always @* case (a) 12'h000: q = {23'b0, pend, 1'b0}; 12'h004: q = {23'b0, en, 1'b0}; 12'h008: q = prio; 12'h00C: q = {29'b0, th}; 12'h010: q = {28'b0, id}; default: q = 32'd0; endcase
endmodule

// The CPU clock stops only when: allowed, CPU in WFI, no bus or DMA or self-test activity, nothing to wake for.
module pmu(input wire clk, input wire rst_n, input wire sel, input wire we, input wire [11:0] a, input wire [31:0] d, output reg [31:0] q,
  input wire wfi, input wire quiet, input wire cpu_irq, input wire test_go, input wire [8:1] pend, output reg core_en);
  reg slp; reg [8:1] mask, wsrc; reg wirq; reg [15:0] cnt;
  wire wake = cpu_irq | (|(pend & mask)) | test_go;          // a JTAG self-test also needs the core clock (R3-01)
  always @(posedge clk or negedge rst_n) if (!rst_n) begin slp <= 0; mask <= 0; wsrc <= 0; wirq <= 0; cnt <= 0; core_en <= 1'b1; end
    else begin
      if (sel && we) case (a) 12'h000: slp <= d[0]; 12'h004: mask <= d[8:1]; 12'h008: begin wsrc <= wsrc & ~d[8:1]; if (d[0]) wirq <= 0; end default: ; endcase
      if (core_en) begin if (slp && wfi && quiet && !wake) core_en <= 1'b0; end
      else if (wake) begin core_en <= 1'b1; wsrc <= wsrc | (pend & mask); if (cpu_irq) wirq <= 1'b1; cnt <= cnt + 16'd1; end
    end
  always @* case (a) 12'h000: q = {31'b0, slp}; 12'h004: q = {23'b0, mask, 1'b0}; 12'h008: q = {23'b0, wsrc, wirq}; 12'h00C: q = {16'b0, cnt}; default: q = 32'd0; endcase
endmodule
`default_nettype wire
