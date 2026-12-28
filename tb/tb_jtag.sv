// tb_jtag.sv : TAP identification, bypass, status, protected MBIST with a planted fault.
`timescale 1ns/1ps
module tb_jtag;
  reg cr = 0, co = 0, por = 0, te = 0, tck = 0, tms = 1, tdi = 0; wire tdo, tdoe; always #10 cr = ~cr; always #500 co = ~co; integer pt = 60;
  soc_core dut(.clk_ref(cr), .clk_alt(1'b0), .clk_aon(co), .por_n(por), .test_en(te), .scan_mode(1'b0), .tck(tck), .tms(tms), .tdi(tdi), .tdo(tdo), .tdo_oe(tdoe), .uart_tx(), .uart_rx(1'b1), .spi_sck(), .spi_cs_n(), .spi_mosi(), .spi_miso(1'b1), .i2c_scl_oe(), .i2c_sda_oe(), .i2c_scl_i(1'b1), .i2c_sda_i(1'b1), .gpio_o(), .gpio_oe(), .gpio_i(8'b0));
  reg o; task c(input m, input di); begin tms = m; tdi = di; #(pt); o = tdo; tck = 1; #(pt); tck = 0; end endtask
  task ir(input [3:0] v); begin c(1,0); c(1,0); c(0,0); c(0,0); for (int k = 0; k < 4; k++) c(k == 3, v[k]); c(1,0); c(0,0); end endtask
  reg [63:0] r; task dr(input [63:0] v, input integer n); begin r = 0; c(1,0); c(0,0); c(0,0); for (int k = 0; k < n; k++) begin c(k == n-1, v[k]); r[k] = o; end c(1,0); c(0,0); end endtask
  reg plant = 0; always @(posedge cr) if (plant) dut.u_sram.g_bank[2].u_ram.mem[11'h123][9] = 1'b1;             // cell stuck at 1
  task bist; begin ir(9); dr(16'hB157, 16); repeat (10) c(0,0); end endtask
  initial begin por = 1; #10 por = 0; #3000 por = 1; #2000; repeat (6) c(1,0); c(0,0); dr(0, 32); if (r[31:0] !== 32'h1D180001) $fatal(1, "CHECKER idcode %h", r[31:0]);
    ir(15); dr(64'hA5F0, 17); if (r[16:1] !== 16'hA5F0 || r[0] !== 0) $fatal(1, "CHECKER bypass %h", r); ir(5); dr(64'h33, 9); if (r[8:1] !== 8'h33) $fatal(1, "CHECKER unknown_is_bypass");
    wait (dut.u_diag.s0 == 32'hBADB0071); bist; ir(8); dr(0, 32); if (r[1:0] !== 0) $fatal(1, "CHECKER interlock: MBIST ran without test_en"); ir(9); te = 1; #1000; dr(16'h1234, 16); repeat (10) c(0,0); ir(8); dr(0, 32); if (r[1:0] !== 0) $fatal(1, "CHECKER key");
    bist; ir(8); dr(0, 32); if (r[0] !== 1) $fatal(1, "CHECKER busy"); do dr(0, 32); while (r[0]); dr(0, 32); if (r[2:0] !== 3'b010) $fatal(1, "CHECKER good memory %b", r[2:0]);
    plant = 1; bist; ir(8); do dr(0, 32); while (r[0]); dr(0, 32); if (r[2:0] !== 3'b110 || dut.bfa !== {2'd2, 11'h123}) $fatal(1, "CHECKER planted fault %b at %h", r[2:0], dut.bfa);
    $display("PASS JTAG: IDCODE, bypass, key, interlock, MBIST clean and with a stuck cell found at word %h", dut.bfa); $finish; end
  initial begin #200ms; $fatal(1, "CHECKER timeout"); end
endmodule
