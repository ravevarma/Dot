// tech_cells.v : every cell that must become a hand-picked library cell in a real process.
// Synthesis for silicon REPLACES this file. Nothing else in the design gates or selects a clock.
`default_nettype none
// Integrated clock gate: the enable is held in a latch while the clock is high, so the
// output can never contain a shortened pulse. "te" forces the clock on for scan.
module tech_icg(input wire clk, input wire en, input wire te, output wire gclk);
  reg q; /* verilator lint_off LATCH */
  always @* if (!clk) q = en | te; /* verilator lint_on LATCH */
  assign gclk = clk & q;
endmodule
module tech_ckand2(input wire a, input wire b, output wire z); assign z = a & b; endmodule
module tech_ckor2 (input wire a, input wire b, output wire z); assign z = a | b; endmodule
// Static selection only: s may change only while both clocks are stopped or in reset (scan entry).
module tech_ckmux2(input wire a, input wire b, input wire s, output wire z); assign z = s ? b : a; endmodule
// One bit, two flip-flops, placed side by side. MTBF depends on library data we do not have.
module tech_sync2(input wire clk, input wire rst_n, input wire d, output wire q);
  (* keep *) reg [1:0] s;
  always @(posedge clk or negedge rst_n) if (!rst_n) s <= 2'b00; else s <= {s[0], d};
  assign q = s[1];
endmodule
`default_nettype wire
