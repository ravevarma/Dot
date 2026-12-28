// dot4_port.v : bus side of the inherited dot4 unit (dot4.v is byte-identical to the supplied file).
`default_nettype none
module dot4_port(input wire clk, input wire rst_n, input wire sel, input wire we, input wire [11:0] a, input wire [31:0] d, output wire [31:0] q, output wire bad);
  wire [31:0] res; wire idle;
  assign bad = sel & we & (a == 12'h004) & ~idle;
  dot4 u(.clk(clk), .resetn(rst_n), .wr_a(sel & we & (a == 12'h000)), .wr_b(sel & we & (a == 12'h004)), .data(d), .result(res), .ready(idle));
  assign q = (a == 12'h008) ? res : (a == 12'h00C) ? {31'b0, idle} : 32'd0;
endmodule
`default_nettype wire
