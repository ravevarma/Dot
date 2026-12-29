// ulx3s_top.v : ULX3S board (Lattice ECP5). 25 MHz oscillator -> 50 MHz reference and 46.2 MHz second clock. The always-on clock comes straight from
// the oscillator, not from the PLL, so the lost-clock detector still works if the PLL stops.
`default_nettype none
module ulx3s_top(input wire clk_25mhz, input wire [1:0] btn, input wire ftdi_txd, output wire ftdi_rxd, output wire [7:0] led, output wire wifi_gpio0, inout wire [1:0] gp, input wire [3:0] gn, output wire tdo);
  wire c50, c46, lock; reg [4:0] n = 5'd0; reg aon = 1'b0;
  (* FREQUENCY_PIN_CLKI = "25", FREQUENCY_PIN_CLKOP = "50", FREQUENCY_PIN_CLKOS = "46.1538", ICP_CURRENT = "12", LPF_RESISTOR = "8" *)
  EHXPLLL #(.PLLRST_ENA("DISABLED"), .INTFB_WAKE("DISABLED"), .STDBY_ENABLE("DISABLED"), .DPHASE_SOURCE("DISABLED"), .OUTDIVIDER_MUXA("DIVA"), .OUTDIVIDER_MUXB("DIVB"), .OUTDIVIDER_MUXC("DIVC"), .OUTDIVIDER_MUXD("DIVD"),
    .CLKI_DIV(1), .CLKOP_ENABLE("ENABLED"), .CLKOP_DIV(12), .CLKOP_CPHASE(11), .CLKOP_FPHASE(0), .CLKOS_ENABLE("ENABLED"), .CLKOS_DIV(13), .CLKOS_CPHASE(12), .CLKOS_FPHASE(0), .FEEDBK_PATH("CLKOP"), .CLKFB_DIV(2))
    pll(.RST(1'b0), .STDBY(1'b0), .CLKI(clk_25mhz), .CLKOP(c50), .CLKOS(c46), .CLKFB(c50), .CLKINTFB(), .PHASESEL0(1'b0), .PHASESEL1(1'b0), .PHASEDIR(1'b1), .PHASESTEP(1'b1), .PHASELOADREG(1'b1), .PLLWAKESYNC(1'b0), .ENCLKOP(1'b0), .LOCK(lock));
  always @(posedge clk_25mhz) if (n == 5'd11) begin n <= 5'd0; aon <= ~aon; end else n <= n + 5'd1;       // 25 / 24 = 1.04 MHz
  assign wifi_gpio0 = 1'b1;                                                                                   // keeps the board switched on
  dot180_fpga u(.clk_ref(c50), .clk_alt(c46), .clk_aon(aon), .good(lock & btn[0]), .uart_tx(ftdi_rxd), .uart_rx(ftdi_txd), .led(led), .i2c_scl(gp[0]), .i2c_sda(gp[1]), .tck(gn[0]), .tms(gn[1]), .tdi(gn[2]), .tdo(tdo), .test_en(gn[3]));
endmodule
`default_nettype wire
