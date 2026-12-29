// mem_fpga.v : FPGA block memories with exactly the behaviour of rtl/tech_sram_2kx32.v and rtl/gen/boot_rom.v,
// and a small SPI flash made of block memory, so the first test needs no extra hardware.
`default_nettype none
module tech_sram_2kx32(input wire clk, input wire cen_n, input wire [3:0] wen_n, input wire [10:0] a, input wire [31:0] d, output wire [31:0] q);
  wire rd = ~cen_n & (&wen_n);                          // q changes only on a pure read
  genvar i; generate for (i = 0; i < 4; i = i + 1) begin : g_byte
    (* ram_style = "block", syn_ramstyle = "block_ram" *) reg [7:0] mem [0:2047]; reg [7:0] r;
    always @(posedge clk) if (~cen_n & ~wen_n[i]) mem[a] <= d[8*i +: 8];
    always @(posedge clk) if (rd) r <= mem[a];
    assign q[8*i +: 8] = r;
  end endgenerate
endmodule
module boot_rom(input wire clk, input wire rst_n, input wire stb, input wire [10:0] adr, output reg ack, output reg [31:0] rdt);
  (* ram_style = "block", rom_style = "block", syn_romstyle = "block_rom" *) reg [31:0] mem [0:2047]; initial $readmemh("build/rom.hex", mem);
  always @(posedge clk) if (stb) rdt <= mem[adr];
  always @(posedge clk or negedge rst_n) if (!rst_n) ack <= 1'b0; else ack <= stb & ~ack;
endmodule
// Read-only SPI flash, command 03h, mode 0. The image appears at 0x00000 and again at 0x10000 (copy B).
module flash_rom #(parameter AW = 13)(input wire sck, input wire cs_n, input wire mosi, output reg miso);
  (* ram_style = "block", rom_style = "block", syn_romstyle = "block_rom" *) reg [7:0] mem [0:(1<<AW)-1]; initial $readmemh("build/fpga_flash.hex", mem);
  reg [4:0] n; reg [2:0] b; reg data, ok; reg [22:0] sh; reg [AW-1:0] adr; reg [7:0] q; wire [23:0] in = {sh, mosi};
  wire last = (n == 5'd31) & ~data; wire more = data & (b == 3'd7);
  wire [AW-1:0] ra = last ? in[AW-1:0] : adr;            // the address is complete in the clock of its last bit
  always @(posedge sck) if (last | more) q <= mem[ra];
  always @(posedge sck or posedge cs_n)
    if (cs_n) begin n <= 5'd0; b <= 3'd0; data <= 1'b0; ok <= 1'b0; sh <= 23'd0; adr <= {AW{1'b0}}; end
    else begin
      sh <= {sh[21:0], mosi};
      if (!data) begin n <= n + 5'd1; if (n == 5'd7) ok <= (in[7:0] == 8'h03); if (last) begin data <= 1'b1; adr <= in[AW-1:0] + 1'b1; end end
      else begin b <= b + 3'd1; if (more) adr <= adr + 1'b1; end
    end
  always @(negedge sck or posedge cs_n) if (cs_n) miso <= 1'b1; else miso <= (data & ok) ? q[3'd7 - b] : 1'b1;
endmodule
`default_nettype wire
