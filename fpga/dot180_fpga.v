// dot180_fpga.v : board-independent FPGA top. A board needs only: one clock, a reset button, a serial port, some LEDs.
`default_nettype none
module dot180_fpga(input wire clk_ref, input wire clk_alt, input wire clk_aon, input wire good,   // three clocks and "clocks are stable and button is not pressed"
  output wire uart_tx, input wire uart_rx, output wire [7:0] led, inout wire i2c_scl, inout wire i2c_sda,
  input wire tck, input wire tms, input wire tdi, output wire tdo, input wire test_en);
  wire sck, cs_n, mosi, miso, sclo, sdao; wire [7:0] go, ge; wire oe;
  flash_rom u_flash(.sck(sck), .cs_n(cs_n), .mosi(mosi), .miso(miso));
  soc_core u_core(.clk_ref(clk_ref), .clk_alt(clk_alt), .clk_aon(clk_aon), .por_n(good), .test_en(test_en), .scan_mode(1'b0),
    .tck(tck), .tms(tms), .tdi(tdi), .tdo(tdo), .tdo_oe(oe), .uart_tx(uart_tx), .uart_rx(uart_rx), .spi_sck(sck), .spi_cs_n(cs_n), .spi_mosi(mosi), .spi_miso(miso),
    .i2c_scl_oe(sclo), .i2c_sda_oe(sdao), .i2c_scl_i(i2c_scl), .i2c_sda_i(i2c_sda), .gpio_o(go), .gpio_oe(ge), .gpio_i(go & ge));
  assign i2c_scl = sclo ? 1'b0 : 1'bz; assign i2c_sda = sdao ? 1'b0 : 1'bz; assign led = go & ge;
endmodule
`default_nettype wire
