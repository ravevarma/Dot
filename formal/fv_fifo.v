// fv_fifo.v : one arbitrary byte value is tracked through the FIFO. Order, count and flags must hold.
module fv_fifo(input clk, input push, pop, input [7:0] d, input [7:0] any);
  reg [1:0] b = 0; always @(posedge clk) if (b != 3) b <= b + 1; wire rst_n = b > 1; wire [7:0] q; wire e, f;
  fifo8 u(clk, rst_n, push, pop, d, q, e, f); reg [3:0] n = 0; wire pu = push & ~f, po = pop & ~e; always @(posedge clk) if (!rst_n) n <= 0; else n <= n + pu - po;
  reg [7:0] v = 0; always @(posedge clk) if (!rst_n) v <= any; reg [3:0] pos = 0; reg tr = 0;
  always @(posedge clk) if (!rst_n) begin tr <= 0; pos <= 0; end else if (!tr && pu && d == v) begin tr <= 1; pos <= n - po; end else if (tr && po) begin if (pos == 0) tr <= 0; pos <= pos - 1; end
  always @(posedge clk) if (b == 3) begin assert (n <= 8); assert (e == (n == 0)); assert (f == (n == 8)); if (tr) assert (pos < n); if (tr && pos == 0) assert (q == v); end
endmodule
