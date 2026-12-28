// Four signed byte products per command. A write to B snapshots both
// operands. A two-stage reduction avoids a multiply-plus-adder critical path.
// Full word, aligned, single-clock MMIO. Host must wait for ready before B.
module dot4(input clk, input resetn, input wr_a, input wr_b,
            input [31:0] data, output reg [31:0] result, output ready);
  reg [31:0] a;
  reg [1:0] valid;
  reg signed [15:0] p[0:3];
  reg signed [16:0] lo,hi;
  assign ready = ~|valid;
  integer i;
  always @(posedge clk) begin
    // Intermediate data is ignored until valid. Running these registers
    // through reset removes the reset/enable fanout at the cost of switching.
    for (i=0;i<4;i=i+1)
      p[i] <= $signed(a[8*i+:8]) * $signed(data[8*i+:8]);
    lo <= p[0]+p[1];
    hi <= p[2]+p[3];
    if (!resetn) begin
      valid <= 0; a <= 0; result <= 0;
    end else begin
      valid <= {valid[0],wr_b && ready};
      if (wr_a) a <= data;
      if (valid[1]) result <= lo+hi;
    end
  end
endmodule
