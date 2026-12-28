// sram_wrapper.v : 32 KiB as four 2048 x 32 banks, shared by the bus and the self-test.
`default_nettype none
module sram_wrapper(input wire clk, input wire rst_n, input wire stb, input wire we, input wire [14:0] adr, input wire [31:0] dat,
  input wire [3:0] sel, output reg ack, output reg err, output wire [31:0] rdt,
  input wire bist_on, input wire bist_en, input wire bist_we, input wire [12:0] bist_a, input wire [31:0] bist_d, output wire [31:0] bist_q);
  wire bus = stb & ~ack & ~bist_on;                 // during self-test the bus gets an error, not garbage
  wire en = bist_on ? bist_en : bus;
  wire w  = bist_on ? bist_we : we;
  wire [12:0] a = bist_on ? bist_a : adr[14:2];
  wire [31:0] d = bist_on ? bist_d : dat;
  wire [3:0]  b = bist_on ? 4'hf : sel;
  reg [1:0] bank_q; wire [31:0] q [0:3];
  genvar i; generate for (i = 0; i < 4; i = i + 1) begin : g_bank
    tech_sram_2kx32 u_ram(.clk(clk), .cen_n(~(en & (a[12:11] == i[1:0]))), .wen_n(~({4{w}} & b)), .a(a[10:0]), .d(d), .q(q[i]));
  end endgenerate
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin ack <= 1'b0; err <= 1'b0; bank_q <= 2'd0; end
    else begin ack <= stb & ~ack; err <= stb & ~ack & bist_on; if (en & ~w) bank_q <= a[12:11]; end
  assign rdt = q[bank_q];
  assign bist_q = q[bank_q];
endmodule

// March C-  { up w0; up r0w1; up r1w0; down r0w1; down r1w0; up r0 }, run with 0x00000000 and 0x55555555
// as background. Finds stuck-at, transition, address-decoder and most coupling faults. Destroys data.
module mbist(input wire clk, input wire rst_n, input wire start, output wire on, output reg busy, output reg done, output reg fail,
  output reg [12:0] fail_a, output reg en, output reg we, output reg [12:0] a, output reg [31:0] d, input wire [31:0] q);
  reg [2:0] el; reg [1:0] ph; reg bg; reg [12:0] n;
  wire down = (el == 3'd3) || (el == 3'd4);
  wire rd   = (el != 3'd0);
  wire wr   = (el != 3'd5);
  wire rv   = (el == 3'd2) || (el == 3'd4);          // value expected
  wire wv   = (el == 3'd1) || (el == 3'd3);          // value written
  wire [31:0] pat = bg ? 32'h5555_5555 : 32'h0000_0000;
  assign on = busy;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin busy <= 0; done <= 0; fail <= 0; fail_a <= 0; en <= 0; we <= 0; a <= 0; d <= 0; el <= 0; ph <= 0; bg <= 0; n <= 0; end
    else begin
      en <= 1'b0; we <= 1'b0;
      if (start && !busy) begin busy <= 1; done <= 0; fail <= 0; fail_a <= 0; el <= 0; ph <= 0; bg <= 0; n <= 0; end
      else if (busy) case (ph)
        2'd0: begin en <= rd; a <= down ? ~n : n; ph <= 2'd1; end           // issue read
        2'd1: ph <= 2'd2;                                                   // macro answers
        2'd2: begin
          if (rd && q != (rv ? ~pat : pat) && !fail) begin fail <= 1'b1; fail_a <= a; end
          en <= wr; we <= wr; d <= wv ? ~pat : pat; ph <= 2'd3; end
        2'd3: begin
          ph <= 2'd0; n <= n + 13'd1;
          if (&n) begin
            if (el != 3'd5) el <= el + 3'd1;
            else begin el <= 3'd0; if (bg) begin busy <= 0; done <= 1; end else bg <= 1'b1; end
          end
        end
      endcase
    end
endmodule
`default_nettype wire
