// soc_top.v : pads around soc_core. The pads are FUNCTIONAL MODELS. A foundry build replaces tech_pad_*
// with licensed 1.8/3.3 V I/O cells and adds supply, ESD, corner and filler pads, which do not exist here.
`default_nettype none
module tech_pad_in(input wire pad, output wire c); assign c = pad; endmodule
module tech_pad_io(inout wire pad, input wire i, input wire oe, output wire c); assign pad = oe ? i : 1'bz; assign c = pad; endmodule
module soc_top(input wire CLK_REF, input wire CLK_ALT, input wire CLK_AON, input wire POR_N, input wire TEST_EN, input wire SCAN_MODE,
  input wire TCK, input wire TMS, input wire TDI, inout wire TDO, inout wire UART_TX, input wire UART_RX,
  inout wire SPI_SCK, inout wire SPI_CS_N, inout wire SPI_MOSI, input wire SPI_MISO, inout wire I2C_SCL, inout wire I2C_SDA, inout wire [7:0] GPIO);
  wire cr, ca, co, po, te, sm, tk, tm, ti, rx, mi, td, tdoe, tx, sck, cs, mo, sclo, sdao, scli, sdai; wire [7:0] go, ge, gi; wire [4:0] nc;
  tech_pad_in p0(CLK_REF, cr), p1(CLK_ALT, ca), p2(CLK_AON, co), p3(POR_N, po), p4(TEST_EN, te), p5(SCAN_MODE, sm), p6(TCK, tk), p7(TMS, tm), p8(TDI, ti), p9(UART_RX, rx), p10(SPI_MISO, mi);
  tech_pad_io q0(TDO, td, tdoe, nc[0]), q1(UART_TX, tx, 1'b1, nc[1]), q2(SPI_SCK, sck, 1'b1, nc[2]), q3(SPI_CS_N, cs, 1'b1, nc[3]), q4(SPI_MOSI, mo, 1'b1, nc[4]);
  tech_pad_io q5(I2C_SCL, 1'b0, sclo, scli), q6(I2C_SDA, 1'b0, sdao, sdai);      // open drain: can only pull low
  genvar i; generate for (i = 0; i < 8; i = i + 1) begin : g_gpio tech_pad_io q(GPIO[i], go[i], ge[i], gi[i]); end endgenerate
  soc_core u_core(.clk_ref(cr), .clk_alt(ca), .clk_aon(co), .por_n(po), .test_en(te), .scan_mode(sm), .tck(tk), .tms(tm), .tdi(ti), .tdo(td), .tdo_oe(tdoe), .uart_tx(tx), .uart_rx(rx),
    .spi_sck(sck), .spi_cs_n(cs), .spi_mosi(mo), .spi_miso(mi), .i2c_scl_oe(sclo), .i2c_sda_oe(sdao), .i2c_scl_i(scli), .i2c_sda_i(sdai), .gpio_o(go), .gpio_oe(ge), .gpio_i(gi));
endmodule
`default_nettype wire
