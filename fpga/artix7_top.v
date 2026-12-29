// artix7_top.v : any Artix-7 board with a 50 MHz oscillator. MMCM: 50 MHz x 18 = 900 MHz, /18 = 50 MHz reference, /19 = 47.4 MHz second clock.
// The always-on clock comes straight from the oscillator, not from the MMCM, so the lost-clock detector still works if the MMCM stops.
`default_nettype none
module artix7_top(input wire clk_50mhz, input wire btn_n, input wire uart_rxd, output wire uart_txd, output wire [7:0] led, inout wire scl, inout wire sda,
  input wire tck, input wire tms, input wire tdi, output wire tdo, input wire test_en);
  wire osc, c0, c1, c50, c47, fb, lock, aon_b; reg [5:0] n = 6'd0; reg aon = 1'b0;
  BUFG u_osc(.I(clk_50mhz), .O(osc));
  MMCME2_BASE #(.CLKIN1_PERIOD(20.0), .CLKFBOUT_MULT_F(18.0), .CLKOUT0_DIVIDE_F(18.0), .CLKOUT1_DIVIDE(19), .DIVCLK_DIVIDE(1))
    u_mmcm(.CLKIN1(clk_50mhz), .CLKFBIN(fb), .CLKFBOUT(fb), .CLKOUT0(c0), .CLKOUT1(c1), .LOCKED(lock), .PWRDWN(1'b0), .RST(1'b0));
  BUFG u_c0(.I(c0), .O(c50)); BUFG u_c1(.I(c1), .O(c47)); BUFG u_aon(.I(aon), .O(aon_b));
  always @(posedge osc) if (n == 6'd23) begin n <= 6'd0; aon <= ~aon; end else n <= n + 6'd1;                 // 50 / 48 = 1.04 MHz
  dot180_fpga u(.clk_ref(c50), .clk_alt(c47), .clk_aon(aon_b), .good(lock & btn_n), .uart_tx(uart_txd), .uart_rx(uart_rxd), .led(led), .i2c_scl(scl), .i2c_sda(sda),
    .tck(tck), .tms(tms), .tdi(tdi), .tdo(tdo), .test_en(test_en));
endmodule
`default_nettype wire
