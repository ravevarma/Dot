// tech_sram_2kx32.v : EXECUTABLE FUNCTIONAL MODEL of a 2048 x 32 single-port SRAM. Not a macro.
// The foundry build must replace it with a compiled macro that meets this contract:
//   rising-edge clock, cen_n low = access, wen_n[i] low = write byte i, read data valid after the
//   same edge (latency 1) and held until the next read, q holds its value during a write.
//   No retention, no sleep pin, contents random at power-up.
`default_nettype none
module tech_sram_2kx32(input wire clk, input wire cen_n, input wire [3:0] wen_n,
                       input wire [10:0] a, input wire [31:0] d, output reg [31:0] q);
  reg [31:0] mem [0:2047];
  always @(posedge clk) if (!cen_n) begin
    if (!wen_n[0]) mem[a][7:0]   <= d[7:0];
    if (!wen_n[1]) mem[a][15:8]  <= d[15:8];
    if (!wen_n[2]) mem[a][23:16] <= d[23:16];
    if (!wen_n[3]) mem[a][31:24] <= d[31:24];
    if (&wen_n)    q <= mem[a];
  end
endmodule
`default_nettype wire
