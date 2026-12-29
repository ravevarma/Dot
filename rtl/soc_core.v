// soc_core.v : the whole chip without pads.
`default_nettype none
module soc_core(input wire clk_ref, input wire clk_alt, input wire clk_aon, input wire por_n, input wire test_en, input wire scan_mode,
  input wire tck, input wire tms, input wire tdi, output wire tdo, output wire tdo_oe,
  output wire uart_tx, input wire uart_rx, output wire spi_sck, output wire spi_cs_n, output wire spi_mosi, input wire spi_miso,
  output wire i2c_scl_oe, output wire i2c_sda_oe, input wire i2c_scl_i, input wire i2c_sda_i, output wire [7:0] gpio_o, output wire [7:0] gpio_oe, input wire [7:0] gpio_i);
  localparam NS = 14;
  wire clk, clkc, rst_n, core_en, aon_rst_unused;           // clk = peripherals, clkc = CPU, fabric, memories, DMA
  wire [1:0] m_req, m_we, m_ack; wire m_err; wire [31:0] m_rdt; wire c_insn, c_wfi, c_ret, c_irq;
  wire [31:0] c_adr, c_dat, d_adr, d_dat; wire [3:0] c_sel;
  wire [NS-1:0] stb, ack, serr; wire swe; wire [31:0] sadr, sdat; wire [3:0] ssel; wire [NS*32-1:0] srdt; wire bus_busy;
  wire irq_t, irq_e; wire [63:0] now;
  dot180_cpu #(.RESET_PC(32'h0)) u_cpu(.clk(clkc), .rst(~rst_n), .req(m_req[0]), .we(m_we[0]), .addr(c_adr), .wdata(c_dat), .wstrb(c_sel), .ack(m_ack[0]), .err(m_err), .rdata(m_rdt),
    .irq_soft(1'b0), .irq_timer(irq_t), .irq_ext(irq_e), .mtime(now), .insn(c_insn), .wfi(c_wfi), .irq_wake(c_irq), .retire(c_ret));
  wire [31:0] e_adr; wire e_valid, e_mst, e_we, e_clr; wire [2:0] e_cause; wire [NS-1:0] quar, q_clr;
  bus_interconnect #(.TMO(64), .NS(NS)) u_bus(.clk(clkc), .rst_n(rst_n), .m_req(m_req), .m_we(m_we), .m_insn({1'b0, c_insn}), .m_adr({d_adr, c_adr}), .m_dat({d_dat, c_dat}), .m_sel({4'hf, c_sel}),
    .m_ack(m_ack), .m_err(m_err), .m_rdt(m_rdt), .s_stb(stb), .s_we(swe), .s_adr(sadr), .s_dat(sdat), .s_sel(ssel), .s_ack(ack), .s_err(serr), .s_rdt(srdt), .busy(bus_busy),
    .e_adr(e_adr), .e_valid(e_valid), .e_mst(e_mst), .e_we(e_we), .e_cause(e_cause), .e_clr(e_clr), .quar(quar), .q_clr(q_clr));
  boot_rom u_rom(.clk(clkc), .rst_n(rst_n), .stb(stb[0]), .adr(sadr[12:2]), .ack(ack[0]), .rdt(srdt[31:0])); assign serr[0] = 1'b0;
  wire bon, bbusy, bdone, bfail, ben, bwe, bgo_d, bgo_j; wire [12:0] bfa, ba; wire [31:0] bd, bq;
  sram_wrapper u_sram(.clk(clkc), .rst_n(rst_n), .stb(stb[1]), .we(swe), .adr(sadr[14:0]), .dat(sdat), .sel(ssel), .ack(ack[1]), .err(serr[1]), .rdt(srdt[63:32]),
    .bist_on(bon), .bist_en(ben), .bist_we(bwe), .bist_a(ba), .bist_d(bd), .bist_q(bq));
  mbist u_bist(.clk(clkc), .rst_n(rst_n), .start(bgo_d | bgo_j), .on(bon), .busy(bbusy), .done(bdone), .fail(bfail), .fail_a(bfa), .en(ben), .we(bwe), .a(ba), .d(bd), .q(bq));
  // register ports, block number = slave number - 2
  wire [11:0] sel, bad; wire [31:0] q [0:11]; wire [11:0] a = sadr[11:0];
  genvar i; generate for (i = 0; i < 12; i = i + 1) begin : g_port
    wb_csr_port u(.clk(clk), .rst_n(rst_n), .stb(stb[i+2]), .ack(ack[i+2]), .err(serr[i+2]), .rdt(srdt[(i+2)*32 +: 32]), .sel(sel[i]), .q(q[i]), .bad(bad[i])); end endgenerate
  assign bad[1] = 1'b0, bad[2] = 1'b0, bad[3] = 1'b0, bad[7] = 1'b0, bad[8] = 1'b0;
  wire warn, dact, irx, itx, ispi, ii2c, igp, idma; wire [8:1] pend;
  dot4_port u_dot(.clk(clk), .rst_n(rst_n), .sel(sel[0]), .we(swe), .a(a), .d(sdat), .q(q[0]), .bad(bad[0]));
  crg_cdc_unit u_crg(.clk_ref(clk_ref), .clk_alt(clk_alt), .clk_aon(clk_aon), .por_n(por_n), .scan_mode(scan_mode), .clk_free(clk), .clk_core(clkc), .rst_n(rst_n), .rst_por_n_aon(aon_rst_unused), .core_en(core_en),
    .crg_sel(sel[1]), .crg_we(swe), .crg_a(a), .wdata(sdat), .crg_q(q[1]), .wdt_sel(sel[9]), .wdt_we(swe), .wdt_a(a), .wdt_q(q[9]), .wdt_err(bad[9]), .wdt_warn(warn));
  pmu u_pmu(.clk(clk), .rst_n(rst_n), .sel(sel[2]), .we(swe), .a(a), .d(sdat), .q(q[2]), .wfi(c_wfi), .quiet(~(bus_busy | dact | bbusy | bgo_d | bgo_j)), .cpu_irq(c_irq), .test_go(bgo_j), .pend(pend), .core_en(core_en));
  intc u_intc(.clk(clk), .rst_n(rst_n), .sel(sel[3]), .we(swe), .a(a), .d(sdat), .q(q[3]), .src({bdone, warn, idma, igp, ii2c, ispi, itx, irx}), .pend(pend), .irq(irq_e));
  uart u_uart(.clk(clk), .rst_n(rst_n), .sel(sel[4]), .we(swe), .a(a), .d(sdat), .q(q[4]), .bad(bad[4]), .irq_rx(irx), .irq_tx(itx), .tx(uart_tx), .rx(uart_rx));
  spi u_spi(.clk(clk), .rst_n(rst_n), .sel(sel[5]), .we(swe), .a(a), .d(sdat), .q(q[5]), .bad(bad[5]), .irq(ispi), .sck(spi_sck), .cs_n(spi_cs_n), .mosi(spi_mosi), .miso(spi_miso));
  i2c u_i2c(.clk(clk), .rst_n(rst_n), .sel(sel[6]), .we(swe), .a(a), .d(sdat), .q(q[6]), .bad(bad[6]), .irq(ii2c), .scl_oe(i2c_scl_oe), .sda_oe(i2c_sda_oe), .scl_i(i2c_scl_i), .sda_i(i2c_sda_i));
  gpio u_gpio(.clk(clk), .rst_n(rst_n), .sel(sel[7]), .we(swe), .a(a), .d(sdat), .q(q[7]), .irq(igp), .po(gpio_o), .oe(gpio_oe), .pi(gpio_i));
  timer u_timer(.clk(clk), .rst_n(rst_n), .sel(sel[8]), .we(swe), .a(a), .d(sdat), .q(q[8]), .irq(irq_t), .now(now));
  dma u_dma(.clk(clkc), .rst_n(rst_n), .sel(sel[10]), .we(swe), .a(a), .d(sdat), .q(q[10]), .bad(bad[10]), .irq(idma), .active(dact),
    .m_req(m_req[1]), .m_we(m_we[1]), .m_adr(d_adr), .m_dat(d_dat), .m_ack(m_ack[1]), .m_err(m_err), .m_rdt(m_rdt));
  wire ten; tech_sync2 u_ten(.clk(clk), .rst_n(rst_n), .d(test_en), .q(ten));
  diag u_diag(.clk(clk), .rst_n(rst_n), .sel(sel[11]), .we(swe), .a(a), .d(sdat), .q(q[11]), .bad(bad[11]), .e_adr(e_adr), .e_valid(e_valid), .e_mst(e_mst), .e_we(e_we), .e_cause(e_cause), .e_clr(e_clr), .quar(quar), .q_clr(q_clr),
    .bist_go(bgo_d), .bist_busy(bbusy), .bist_done(bdone), .bist_fail(bfail), .bist_a(bfa), .test_en_s(ten));
  reg slp_q; always @(posedge clk or negedge rst_n) if (!rst_n) slp_q <= 1'b0; else slp_q <= ~core_en;
  jtag_tap u_tap(.tck(tck), .por_n(por_n), .scan_mode(scan_mode), .tms(tms), .tdi(tdi), .tdo(tdo), .tdo_oe(tdo_oe), .clk(clk), .rst_n(rst_n), .test_en_s(ten), .core_on(core_en),
    .status({slp_q, 1'b0, bfail, bdone, bbusy}), .bist_start(bgo_j));
endmodule
`default_nettype wire
