// fv_timer.v : the timer equals plain 64-bit arithmetic in every clock, for every sequence of register writes. (R3-04)
module fv_timer(input clk, input sel, input we, input [11:0] a, input [31:0] d);
  reg rst_n = 0; always @(posedge clk) rst_n <= 1; wire [63:0] now; wire irq;
  timer u(.clk(clk), .rst_n(rst_n), .sel(sel), .we(we), .a(a), .d(d), .q(), .irq(irq), .now(now));
  reg [63:0] r = 0, c = ~64'd0; reg [15:0] p = 49, k = 0; reg e = 1; wire t = e && k >= p; reg w = 0;
  always @(posedge clk) if (rst_n) begin
    if (sel && we && a == 12'h000) r <= {r[63:32], d}; else if (sel && we && a == 12'h004) r <= {d, r[31:0]}; else if (t) r <= r + 1;      // a write replaces the tick
    if (e) k <= t ? 0 : k + 1; if (sel && we && a == 12'h010) p <= d[15:0]; if (sel && we && a == 12'h014) e <= d[0]; end
  always @* assert (now == r);
endmodule
