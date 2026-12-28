`timescale 1ns/1ps
// Replace only the ROM image. Match the timing of rtl/gen/boot_rom.v.
module boot_rom(input wire clk,rst_n,stb,input wire [10:0] adr,output reg ack,output reg [31:0] rdt);
 reg [31:0] mem[0:2047];
 always @(posedge clk or negedge rst_n)
 if(!rst_n) begin ack<=0;rdt<=0;end else begin ack<=stb & ~ack;if(stb)rdt<=mem[adr];end
endmodule
module fixture;
 reg cr=0,ca=0,co=0,por=1;
 always #10 cr=~cr;always #11 ca=~ca;always #500 co=~co;
 initial begin #2 por=0;#2100 por=1;#100000 $fatal(1,"setup timeout");end
 soc_core dut(.clk_ref(cr),.clk_alt(ca),.clk_aon(co),.por_n(por),.test_en(1'b0),.scan_mode(1'b0),
 .tck(1'b0),.tms(1'b1),.tdi(1'b0),.uart_rx(1'b1),.spi_miso(1'b1),.i2c_scl_i(1'b1),.i2c_sda_i(1'b1),.gpio_i(8'b0));
endmodule
