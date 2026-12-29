// tb_scan.sv : the scan HOOKS (no scan chains exist). In scan_mode every state that random shifted data can leave behind must keep
// both system clocks equal to clk_ref and every reset equal to the por_n pin.
`timescale 1ns/1ps
module tb_scan; reg cr = 0, por = 1, sm = 1; integer n, seed = 1; integer e0, e1, e2, r;
  soc_core dut(.clk_ref(cr), .clk_alt(1'b0), .clk_aon(1'b0), .por_n(por), .test_en(1'b0), .scan_mode(sm), .tck(1'b0), .tms(1'b1), .tdi(1'b0), .tdo(), .tdo_oe(), .uart_tx(), .uart_rx(1'b1), .spi_sck(), .spi_cs_n(), .spi_mosi(), .spi_miso(1'b1), .i2c_scl_oe(), .i2c_sda_oe(), .i2c_scl_i(1'b1), .i2c_sda_i(1'b1), .gpio_o(), .gpio_oe(), .gpio_i(8'b0));
  always @(posedge dut.clk) e1++; always @(posedge dut.clkc) e2++;
  wire [6:0] rs = {dut.rst_n, dut.u_crg.ref_rst_n, dut.u_crg.alt_rst_n, dut.u_crg.rst_mux_n, dut.u_crg.aon_n, dut.u_crg.saon_n, dut.u_tap.trst_n};
  initial begin #5 por = 0; #20; if (rs !== 7'h00) $fatal(1, "CHECKER resets %b while por_n low", rs); por = 1; #1; if (rs !== 7'h7f) $fatal(1, "CHECKER resets %b, must follow the pin without a clock", rs);
    for (n = 0; n < 2000; n++) begin r = $urandom; force dut.core_en = r[0]; force dut.u_crg.div_en = r[1]; force dut.u_crg.sysrst = r[2]; force dut.u_crg.force_q = r[3]; force dut.u_crg.ref_en = r[4]; force dut.u_crg.alt_en = r[5];
      #3 e0 = 0; e1 = 0; e2 = 0; repeat (3) begin #10 cr = 1; e0++; #1 if (!dut.clk || !dut.clkc) $fatal(1, "CHECKER clock high state %b", r[5:0]); #9 cr = 0; #1 if (dut.clk || dut.clkc) $fatal(1, "CHECKER clock low state %b", r[5:0]); end
      if (e1 != e0 || e2 != e0) $fatal(1, "CHECKER edges %0d %0d of %0d state %b", e1, e2, e0, r[5:0]); if (rs !== 7'h7f) $fatal(1, "CHECKER resets %b state %b", rs, r[5:0]); end
    $display("PASS scan hooks: %0d random states, both clocks follow clk_ref, all 7 resets follow por_n", n); $finish; end
endmodule
