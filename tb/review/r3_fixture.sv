`timescale 1ns/1ps
// Round 3 chip fixture with a JTAG driver. Define R3_ROM to replace the boot ROM by a small test program.
`ifdef R3_ROM
module boot_rom(input wire clk,rst_n,stb,input wire [10:0] adr,output reg ack,output reg [31:0] rdt);
 reg [31:0] mem[0:2047];
 always @(posedge clk or negedge rst_n) if(!rst_n) begin ack<=0;rdt<=0;end else begin ack<=stb & ~ack;if(stb)rdt<=mem[adr];end
endmodule
`endif
module r3_fixture;
 reg cr=0,ca=0,co=0,por=1,te=1,tck=0,tms=1,tdi=0,o; wire tdo,tdoe; reg [63:0] r;
 always #10 cr=~cr; always #11 ca=~ca; always #500 co=~co;
 initial begin #2 por=0;#2100 por=1; end
 soc_core dut(.clk_ref(cr),.clk_alt(ca),.clk_aon(co),.por_n(por),.test_en(te),.scan_mode(1'b0),.tck(tck),.tms(tms),.tdi(tdi),.tdo(tdo),.tdo_oe(tdoe),
  .uart_tx(),.uart_rx(1'b1),.spi_sck(),.spi_cs_n(),.spi_mosi(),.spi_miso(1'b1),.i2c_scl_oe(),.i2c_sda_oe(),.i2c_scl_i(1'b1),.i2c_sda_i(1'b1),.gpio_o(),.gpio_oe(),.gpio_i(8'b0));
 task c(input m,input di); begin tms=m;tdi=di;#60;o=tdo;tck=1;#60;tck=0;end endtask
 task tlr; begin repeat(8) c(1,0); c(0,0); end endtask
 task ir(input [3:0] v); integer k; begin c(1,0);c(1,0);c(0,0);c(0,0);for(k=0;k<4;k=k+1)c(k==3,v[k]);c(1,0);c(0,0);end endtask
 task dr(input [63:0] v,input integer n); integer k; begin r=0;c(1,0);c(0,0);c(0,0);for(k=0;k<n;k=k+1)begin c(k==n-1,v[k]);r[k]=o;end c(1,0);c(0,0);end endtask   // ends one TCK after UPDATE-DR
 task skip_to_last_word; begin @(negedge dut.clkc); dut.u_bist.el=5; dut.u_bist.bg=1; dut.u_bist.n=13'h1ff0; dut.u_bist.ph=0; dut.u_bist.en=0; dut.u_bist.we=0; end endtask
endmodule
