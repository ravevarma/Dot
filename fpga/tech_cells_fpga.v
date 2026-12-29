// tech_cells_fpga.v : FPGA version of rtl/tech_cells.v. Same module names, so the design files stay untouched.
// Choose the family with FPGA_ECP5, FPGA_XILINX or FPGA_GOWIN. Without any of them a simulation model is used.
`default_nettype none
module fpga_clkgate(input wire clk, input wire en, output wire gclk);
`ifdef FPGA_ECP5
  DCCA u(.CLKI(clk), .CE(en), .CLKO(gclk));
`elsif FPGA_XILINX
  BUFGCE u(.I(clk), .CE(en), .O(gclk));
`elsif FPGA_GOWIN
  DQCE u(.CLKIN(clk), .CE(en), .CLKOUT(gclk));
`else
  // stricter than the silicon cell: the enable must be ready half a clock earlier
  reg q = 1'b0; always @(negedge clk) q <= en; assign gclk = clk & q;
`endif
endmodule
module tech_icg(input wire clk, input wire en, input wire te, output wire gclk); fpga_clkgate u(.clk(clk), .en(en | te), .gclk(gclk)); endmodule
// Lookup tables in the clock path: allowed here because only ONE input can move at a time (the enables change while their clock is low
// and the other branch is closed), and the global clock buffers follow directly behind.
(* keep_hierarchy *) module tech_ckand2(input wire a, input wire b, output wire z); assign z = a & b; endmodule
module tech_ckor2 (input wire a, input wire b, output wire z); assign z = a | b; endmodule
module tech_ckmux2(input wire a, input wire b, input wire s, output wire z); assign z = s ? b : a; endmodule
module tech_sync2(input wire clk, input wire rst_n, input wire d, output wire q);
  (* keep, ASYNC_REG = "TRUE", syn_preserve = 1 *) reg [1:0] s;
  always @(posedge clk or negedge rst_n) if (!rst_n) s <= 2'b00; else s <= {s[0], d};
  assign q = s[1];
endmodule
`default_nettype wire
