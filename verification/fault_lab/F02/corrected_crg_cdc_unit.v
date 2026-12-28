// ============================================================================
// crg_cdc_unit.v : clocks, resets, lost-clock detector and watchdog.
// Domains: clk_ref, clk_alt (asynchronous sources), clk_mux -> clk_free -> clk_core (one synchronous
// family), clk_aon (slow, always running, must be slower than clk_free/8).
// Everything that must survive a stopped system clock lives in the clk_aon part.
// ============================================================================
`default_nettype none
module crg_cdc_unit(
  input  wire clk_ref, input wire clk_alt, input wire clk_aon, input wire por_n, input wire scan_mode,
  output wire clk_free, output wire clk_core, output wire rst_n, output wire rst_por_n_aon,
  input  wire core_en,
  // CRG registers
  input  wire crg_sel, input wire crg_we, input wire [11:0] crg_a, input wire [31:0] wdata, output reg [31:0] crg_q,
  // watchdog registers
  input  wire wdt_sel, input wire wdt_we, input wire [11:0] wdt_a, output reg [31:0] wdt_q, output wire wdt_err,
  output wire wdt_warn);

  // ---- glitch-free source selection -----------------------------------------------------------
  // A branch may open only after the OTHER branch reports closed, and each enable changes only on the
  // falling edge of its own clock. Result: a gap while switching, never a short pulse.
  reg  sel_alt; wire force_ref, clk_mux, clk_sel;
  reg  ref_en, alt_en;
  wire ref_rst_n, alt_rst_n, ref_go, alt_go, gref, galt;
  cdc_reset u_rref(.clk(clk_ref), .arst_n(por_n), .bypass(scan_mode), .rst_n(ref_rst_n));
  // Losing the clock closes the alternate branch asynchronously: its own clock may be dead.
  cdc_reset u_ralt(.clk(clk_alt), .arst_n(por_n & ~force_ref), .bypass(scan_mode), .rst_n(alt_rst_n));
  reg sel_ref_q, sel_alt_q;                       // registered so that only flip-flops cross
  tech_sync2 u_sref(.clk(clk_ref), .rst_n(ref_rst_n), .d(sel_ref_q), .q(ref_go));
  tech_sync2 u_salt(.clk(clk_alt), .rst_n(alt_rst_n), .d(sel_alt_q), .q(alt_go));
  wire alt_en_r, ref_en_c;
  tech_sync2 u_aoff(.clk(clk_ref), .rst_n(ref_rst_n), .d(alt_en), .q(alt_en_r));
  tech_sync2 u_roff(.clk(clk_alt), .rst_n(alt_rst_n), .d(ref_en), .q(ref_en_c));
  always @(negedge clk_ref or negedge ref_rst_n) if (!ref_rst_n) ref_en <= 1'b0; else ref_en <= ref_go & ~alt_en_r;
  always @(negedge clk_alt or negedge alt_rst_n) if (!alt_rst_n) alt_en <= 1'b0; else alt_en <= alt_go & ~ref_en_c;
  tech_ckand2 u_gref(.a(clk_ref), .b(ref_en), .z(gref));
  tech_ckand2 u_galt(.a(clk_alt), .b(alt_en), .z(galt));
  tech_ckor2  u_gor (.a(gref), .b(galt), .z(clk_sel));
  tech_ckmux2 u_scan(.a(clk_sel), .b(clk_ref), .s(scan_mode), .z(clk_mux));
  // After a reset there is no system clock until one branch opens, so the request flip-flops use the
  // reference clock and get the software wish through a synchroniser.
  wire sel_alt_r;
  tech_sync2 u_wish(.clk(clk_ref), .rst_n(ref_rst_n), .d(sel_alt), .q(sel_alt_r));
  always @(posedge clk_ref or negedge ref_rst_n)
    if (!ref_rst_n) begin sel_ref_q <= 1'b1; sel_alt_q <= 1'b0; end
    else begin sel_ref_q <= ~sel_alt_r; sel_alt_q <= sel_alt_r; end

  // ---- divider (skips pulses) and core gate ------------------------------------------------------
  reg [3:0] div, dcnt; reg div_en; wire rst_mux_n;
  cdc_reset u_rmux(.clk(clk_mux), .arst_n(por_n), .bypass(scan_mode), .rst_n(rst_mux_n));
  always @(posedge clk_mux or negedge rst_mux_n)
    if (!rst_mux_n) begin dcnt <= 4'd0; div_en <= 1'b1; end
    else if (dcnt >= div) begin dcnt <= 4'd0; div_en <= 1'b1; end     // ">=" survives a smaller DIV
    else begin dcnt <= dcnt + 4'd1; div_en <= 1'b0; end
  tech_icg u_idiv (.clk(clk_mux),  .en(div_en),  .te(scan_mode), .gclk(clk_free));
  tech_icg u_icore(.clk(clk_free), .en(core_en), .te(scan_mode), .gclk(clk_core));

  // ---- system reset, produced in the always-on domain -------------------------------------------------
  wire aon_n, sys_req_any; reg sysrst; reg [3:0] stretch;
  cdc_reset u_raon(.clk(clk_aon), .arst_n(por_n), .bypass(scan_mode), .rst_n(aon_n));
  assign rst_por_n_aon = aon_n;
  wire sys_arst_n = por_n & (scan_mode | ~sysrst);
  cdc_reset u_rsys(.clk(clk_free), .arst_n(sys_arst_n), .bypass(scan_mode), .rst_n(rst_n));
  wire saon_n;                                     // always-on logic that must reset WITH the system
  cdc_reset u_rsa (.clk(clk_aon),  .arst_n(sys_arst_n), .bypass(scan_mode), .rst_n(saon_n));

  // ---- lost-clock detector: ask the system clock to echo a bit ------------------------------------------
  reg ping, echo; wire ping_s, echo_a; reg [3:0] quiet; reg lost; reg force_q;
  tech_sync2 u_ping(.clk(clk_mux), .rst_n(rst_mux_n), .d(ping), .q(ping_s));
  always @(posedge clk_mux or negedge rst_mux_n) if (!rst_mux_n) echo <= 1'b0; else echo <= ping_s;
  tech_sync2 u_echo(.clk(clk_aon), .rst_n(aon_n), .d(echo), .q(echo_a));
  always @(posedge clk_aon or negedge aon_n)
    if (!aon_n) begin ping <= 1'b0; quiet <= 4'd0; lost <= 1'b0; end
    else begin
      lost <= 1'b0;
      if (echo_a == ping) begin ping <= ~ping; quiet <= 4'd0; end
      else if (quiet == 4'd11) begin lost <= 1'b1; quiet <= 4'd0; end
      else quiet <= quiet + 4'd1;
    end

  // ---- watchdog -----------------------------------------------------------------------------------------
  localparam KICK = 16'h6B1C;
  reg [15:0] load; reg en; wire busy_n; wire cmd_v; wire [16:0] cmd_q;
  wire w_cfg  = wdt_sel & wdt_we & (wdt_a == 12'h000 || (wdt_a == 12'h004));
  wire w_kick = wdt_sel & wdt_we & (wdt_a == 12'h008) & (wdata[15:0] == KICK);
  assign wdt_err = wdt_sel & wdt_we & (~busy_n | (wdt_a == 12'h008 & wdata[15:0] != KICK));
  wire        en_n   = en | (wdt_a == 12'h004 & wdata[0]);
  wire [15:0] load_n = (wdt_a == 12'h000) ? wdata[15:0] : load;
  wire go = (w_cfg | w_kick) & busy_n;
  always @(posedge clk_free or negedge rst_n)
    if (!rst_n) begin load <= 16'hFFFF; en <= 1'b0; end
    else if (go && !w_kick) begin load <= load_n; en <= en_n; end
  // each command carries the full settings and restarts the count
  cdc_handshake #(.W(17)) u_cmd(.sclk(clk_free), .srst_n(rst_n), .svalid(go), .sdata(w_kick ? {en, load} : {en_n, load_n}),
    .sready(busy_n), .dclk(clk_aon), .drst_n(saon_n), .dvalid(cmd_v), .ddata(cmd_q));
  reg [15:0] cnt; reg run, warn_t, expired;
  wire [16:0] warn_at = {2'b00, cmd_q[15:1]} + {16'd0, cmd_q[0]} + 17'd1;      // LOAD - LOAD/2 + 1
  always @(posedge clk_aon or negedge saon_n)
    if (!saon_n) begin cnt <= 16'd0; run <= 1'b0; warn_t <= 1'b0; expired <= 1'b0; end
    else begin
      expired <= 1'b0;
      if (cmd_v) begin run <= cmd_q[16]; cnt <= cmd_q[15:0]; end
      else if (run) begin
        // The clock edge that takes the count from 1 to 0 is number LOAD, so the decision is made at 1, not at 0.
        // Same for the warning at edge LOAD/2 (rounded down). LOAD 0 acts as 1. (Review finding R1-02: both were one late.)
        if (cnt <= 16'd1) expired <= 1'b1; else cnt <= cnt - 16'd1;
        if ({1'b0, cnt} == warn_at) warn_t <= ~warn_t;
      end
    end
  wire warn_s; reg warn_q;
  tech_sync2 u_warn(.clk(clk_free), .rst_n(rst_n), .d(warn_t), .q(warn_s));
  always @(posedge clk_free or negedge rst_n) if (!rst_n) warn_q <= 1'b0; else warn_q <= warn_s;
  assign wdt_warn = warn_s ^ warn_q;

  // ---- reset request, cause, and minimum length ------------------------------------------------------------
  reg swreq; wire sw_a; reg [3:0] cause;            // cause: POR, WDT, LOST, SW
  tech_sync2 u_sw(.clk(clk_aon), .rst_n(aon_n), .d(swreq), .q(sw_a));
  assign sys_req_any = lost | expired | sw_a;
  always @(posedge clk_aon or negedge aon_n)
    // Power-on takes the same path as every other reset: request active, then a counted length. So even a very short
    // por_n pulse gives a full-length reset. (Review finding R1-01: por_n used to skip the counter.)
    // Consequence: without clk_aon the chip never leaves reset.
    if (!aon_n) begin sysrst <= 1'b1; stretch <= 4'd7; cause <= 4'b0001; force_q <= 1'b0; end
    else if (!sysrst) begin
      force_q <= 1'b0;
      if (sys_req_any) begin
        sysrst <= 1'b1; stretch <= 4'd7; force_q <= lost;
        cause <= lost ? 4'b0100 : expired ? 4'b0010 : 4'b1000;
      end
    end else if (stretch != 4'd0) stretch <= stretch - 4'd1;
    else sysrst <= 1'b0;
  assign force_ref = force_q & ~scan_mode;

  // ---- CRG registers ----------------------------------------------------------------------------------------
  wire ref_on_s, alt_on_s; wire [3:0] cause_s;
  tech_sync2 u_ro(.clk(clk_free), .rst_n(rst_n), .d(ref_en), .q(ref_on_s));
  tech_sync2 u_ao(.clk(clk_free), .rst_n(rst_n), .d(alt_en), .q(alt_on_s));
  genvar i; generate for (i = 0; i < 4; i = i + 1) begin : g_cause   // changes only while we are in reset
    tech_sync2 u_c(.clk(clk_free), .rst_n(rst_n), .d(cause[i]), .q(cause_s[i])); end endgenerate
  always @(posedge clk_free or negedge rst_n)
    if (!rst_n) begin sel_alt <= 1'b0; div <= 4'd0; swreq <= 1'b0; end
    else if (crg_sel && crg_we) case (crg_a)
      12'h004: sel_alt <= wdata[0];
      12'h00C: div <= wdata[3:0];
      12'h014: if (wdata[15:0] == 16'h5AFE) swreq <= 1'b1;   // stays until the reset it causes
      default: ;
    endcase
  always @* case (crg_a)
    12'h000: crg_q = 32'hD018_0200;
    12'h004: crg_q = {31'b0, sel_alt};
    12'h008: crg_q = {29'b0, (alt_on_s == sel_alt) && (ref_on_s == !sel_alt), alt_on_s, ref_on_s};
    12'h00C: crg_q = {28'b0, div};
    12'h010: crg_q = {28'b0, cause_s};
    default: crg_q = 32'd0;
  endcase
  always @* case (wdt_a)
    12'h000: wdt_q = {16'b0, load};
    12'h004: wdt_q = {31'b0, en};
    12'h00C: wdt_q = {31'b0, ~busy_n};
    default: wdt_q = 32'd0;
  endcase
endmodule
`default_nettype wire
