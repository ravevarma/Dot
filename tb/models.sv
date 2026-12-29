// models.sv : independent bench models of the parts around the chip.
`timescale 1ns/1ps
module flash_model(input wire sck, input wire cs_n, input wire mosi, output reg miso);   // SPI NOR, modes 0 and 3, commands 03 and 9F
  reg [7:0] m [0:131071]; integer n; reg [31:0] c; reg [23:0] ad; string f;
  initial begin miso = 1; n = 0; c = 0; ad = 0; if ($value$plusargs("flash=%s", f)) $readmemh(f, m); end
  always @(posedge cs_n) begin n = 0; miso = 1; end
  always @(posedge sck) if (!cs_n) begin if (n < 32) c = {c[30:0], mosi}; n = n + 1; if (n == 32) ad = c[23:0]; end
  wire [7:0] cmd8 = (n >= 8 && n <= 32) ? 8'(c >> (n - 8)) : c[31:24];
  localparam [23:0] ID = 24'hEF4015; integer o;
  always @(negedge sck) if (!cs_n) begin
    if (n >= 32 && c[31:24] == 8'h03) begin o = n - 32; miso <= #6 m[17'(ad + o/8)][7 - (o % 8)]; end
    else if (n >= 8 && n < 32 && cmd8 == 8'h9F) miso <= #6 ID[31 - n];
  end
endmodule
module i2c_target(inout wire scl, inout wire sda);   // answers 0x50 (register file). 0x51 holds SCL low for 60 us after its address
  reg sd = 0, sc = 0; assign sda = sd ? 1'b0 : 1'bz; assign scl = sc ? 1'b0 : 1'bz;
  reg [7:0] mem [0:255]; reg [7:0] sh, ptr; integer n; integer w; reg active, rd, first, isaddr; initial begin n = 0; active = 0; rd = 0; ptr = 0; first = 0; isaddr = 0; sh = 0; end
  always @(negedge sda) if (scl === 1'b1) begin active = 1; isaddr = 1; n = 0; rd = 0; sd = 0; end           // START
  always @(posedge sda) if (scl === 1'b1) begin active = 0; sd = 0; end                                     // STOP
  always @(posedge scl) if (active) begin if (n < 8) sh = {sh[6:0], sda}; else if (rd && sda !== 1'b0) active = 0; else if (rd && !isaddr) ptr = ptr + 1; n = n + 1; end
  always @(negedge scl) if (active) begin #20;
    if (n == 8 && !(rd && !isaddr)) begin
      if (isaddr) begin
        if (sh[7:1] == 7'h50) begin sd = 1; rd = sh[0]; first = !sh[0]; end
        else if (sh[7:1] == 7'h51) begin active = 0; sc = 1; #60000; sc = 0; end
        else active = 0;
      end else begin sd = 1; if (first) begin ptr = sh; first = 0; end else begin mem[ptr] = sh; ptr = ptr + 1; end end
      if (active && $urandom_range(3) == 0) begin sc = 1; w = $urandom_range(3000, 100); #(w); sc = 0; end          // legal clock stretch
    end else if (n >= 9 || (n == 8)) begin
      if (n == 9) begin n = 0; isaddr = 0; end
      if (rd) sd = (n < 8) ? ~mem[ptr][7 - n] : 0; else sd = 0;
    end else if (rd && !isaddr) sd = ~mem[ptr][7 - n];
  end
endmodule
