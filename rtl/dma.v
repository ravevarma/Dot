// dma.v : copies words from ROM or SRAM to SRAM. Addresses always go up. Everything is checked
// before the first transfer: alignment, length, range (no wrap) and overlap that would corrupt data.
`default_nettype none
module dma(input wire clk, input wire rst_n, input wire sel, input wire we, input wire [11:0] a, input wire [31:0] d,
  output reg [31:0] q, output wire bad, output wire irq, output wire active,
  output reg m_req, output reg m_we, output reg [31:0] m_adr, output reg [31:0] m_dat, input wire m_ack, input wire m_err, input wire [31:0] m_rdt);
  reg [31:0] src, dst; reg [15:0] len, cnt; reg busy, done, err, ie, stop, gap; reg [2:0] code;
  assign active = busy; assign irq = ie & (done | err);
  wire w = sel & we;
  assign bad = w & busy & (a == 12'h000 || a == 12'h004 || a == 12'h008) | w & (a == 12'h00C) & d[0] & (busy | d[1]);
  // CTRL: START alone or ABORT alone. START while busy, or both bits together, is a bus error and changes nothing
  // (review finding R2-02: a refused write used to abort the running transfer).
  wire abort = w & (a == 12'h00C) & d[1] & ~d[0];
  wire start = w & (a == 12'h00C) & d[0] & ~d[1] & ~busy;
  wire [32:0] se = {1'b0, src} + {17'b0, len}, de = {1'b0, dst} + {17'b0, len};   // one past the end
  wire s_ok = (src[31:13] == 0 && se <= 33'h2000) || (src[31:15] == 17'd2 && se <= 33'h18000);
  wire d_ok = (dst[31:15] == 17'd2 && de <= 33'h18000);
  wire [2:0] chk = (src[1:0] != 0 || dst[1:0] != 0 || len[1:0] != 0 || len == 0) ? 3'd1 : !(s_ok && d_ok) ? 3'd2 :
                   (dst > src && {1'b0, dst} < se) ? 3'd3 : 3'd0;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin src<=0; dst<=0; len<=0; cnt<=0; busy<=0; done<=0; err<=0; ie<=0; stop<=0; gap<=0; code<=0; m_req<=0; m_we<=0; m_adr<=0; m_dat<=0; end
    else begin
      if (w) case (a)
        12'h000: if (!busy) src <= d;
        12'h004: if (!busy) dst <= d;
        12'h008: if (!busy) len <= d[15:0];
        12'h00C: if (busy && abort) stop <= 1'b1;
        12'h010: begin if (d[1]) done <= 1'b0; if (d[2]) err <= 1'b0; end
        12'h014: ie <= d[0];
        default: ;
      endcase
      if (start) begin
        done <= 0; err <= 0; code <= chk; cnt <= 0; stop <= 0;
        if (chk != 0) err <= 1'b1;
        else begin busy <= 1; m_req <= 1; m_we <= 0; m_adr <= src; gap <= 0; end
      end else if (busy) begin
        if (gap) begin gap <= 0; m_req <= 1; end          // req was low for one clock: new transaction
        else if (m_req && m_ack) begin
          m_req <= 0;
          if (m_err) begin busy <= 0; err <= 1; code <= m_we ? 3'd5 : 3'd4; end
          else if (!m_we) begin m_we <= 1; m_adr <= dst + {16'b0, cnt}; m_dat <= m_rdt; gap <= 1; end
          else begin
            cnt <= cnt + 16'd4;
            if (cnt + 16'd4 == len) begin busy <= 0; done <= 1; end   // finished beats a late abort
            else if (stop || abort) begin busy <= 0; err <= 1; code <= 3'd6; end
            else begin m_we <= 0; m_adr <= src + {16'b0, cnt} + 32'd4; gap <= 1; end
          end
        end
      end
    end
  always @* case (a)
    12'h000: q = src; 12'h004: q = dst; 12'h008: q = {16'b0, len};
    12'h010: q = {25'b0, code, 1'b0, err, done, busy};
    12'h014: q = {31'b0, ie}; 12'h018: q = {16'b0, cnt}; default: q = 32'd0;
  endcase
endmodule
`default_nettype wire
