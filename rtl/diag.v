`default_nettype none
module diag(input wire clk, input wire rst_n, input wire sel, input wire we, input wire [11:0] a, input wire [31:0] d, output reg [31:0] q, output wire bad,
  input wire [31:0] e_adr, input wire e_valid, input wire e_mst, input wire e_we, input wire [2:0] e_cause, output wire e_clr, input wire [13:0] quar, output wire [13:0] q_clr,
  output wire bist_go, input wire bist_busy, input wire bist_done, input wire bist_fail, input wire [12:0] bist_a, input wire test_en_s);
  reg [31:0] s0, s1;
  assign e_clr = sel & we & (a == 12'h00C) & d[0];
  assign q_clr = (sel & we & (a == 12'h010)) ? d[13:0] : 14'd0;
  wire bk = sel & we & (a == 12'h014);
  assign bist_go = bk & (d[15:0] == 16'hB157) & ~bist_busy; assign bad = bk & ~bist_go;
  always @(posedge clk or negedge rst_n) if (!rst_n) begin s0 <= 0; s1 <= 0; end else if (sel && we) begin if (a == 12'h000) s0 <= d; if (a == 12'h004) s1 <= d; end
  always @* case (a) 12'h000: q = s0; 12'h004: q = s1; 12'h008: q = e_adr; 12'h00C: q = {25'b0, e_cause, 1'b0, e_we, e_mst, e_valid}; 12'h010: q = {18'b0, quar};
    12'h018: q = {29'b0, bist_fail, bist_done, bist_busy}; 12'h01C: q = {19'b0, bist_a}; 12'h020: q = {31'b0, test_en_s}; default: q = 32'd0; endcase
endmodule
`default_nettype wire
