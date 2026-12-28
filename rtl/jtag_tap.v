// jtag_tap.v : IEEE 1149.1 style TAP with IDCODE, BYPASS, STATUS and MBIST. No boundary scan, no CPU debug.
// IDCODE has manufacturer field 0 because no JEDEC number is assigned to this project.
`default_nettype none
module jtag_tap(input wire tck, input wire por_n, input wire scan_mode, input wire tms, input wire tdi, output reg tdo, output reg tdo_oe,
  input wire clk, input wire rst_n, input wire test_en_s, input wire core_on, input wire [4:0] status, output reg bist_start);
  localparam TLR=4'd0,RTI=4'd1,SDS=4'd2,CDR=4'd3,SHD=4'd4,E1D=4'd5,PDR=4'd6,E2D=4'd7,UDR=4'd8,SIS=4'd9,CIR=4'd10,SHI=4'd11,E1I=4'd12,PIR=4'd13,E2I=4'd14,UIR=4'd15;
  localparam I_ID=4'h1, I_STAT=4'h8, I_BIST=4'h9;
  wire trst_n; cdc_reset u_r(.clk(tck), .arst_n(por_n), .bypass(scan_mode), .rst_n(trst_n));
  reg [3:0] s, ir, irs; reg [31:0] dr; reg req; wire ack_t; wire [4:0] st;
  genvar i; generate for (i = 0; i < 5; i = i + 1) begin : g_st tech_sync2 u(.clk(tck), .rst_n(trst_n), .d(status[i]), .q(st[i])); end endgenerate
  always @(posedge tck or negedge trst_n) if (!trst_n) s <= TLR; else case (s)
    TLR: s <= tms ? TLR : RTI; RTI: s <= tms ? SDS : RTI; SDS: s <= tms ? SIS : CDR; CDR: s <= tms ? E1D : SHD; SHD: s <= tms ? E1D : SHD;
    E1D: s <= tms ? UDR : PDR; PDR: s <= tms ? E2D : PDR; E2D: s <= tms ? UDR : SHD; UDR: s <= tms ? SDS : RTI; SIS: s <= tms ? TLR : CIR;
    CIR: s <= tms ? E1I : SHI; SHI: s <= tms ? E1I : SHI; E1I: s <= tms ? UIR : PIR; PIR: s <= tms ? E2I : PIR; E2I: s <= tms ? UIR : SHI; UIR: s <= tms ? SDS : RTI; endcase
  always @(posedge tck or negedge trst_n) if (!trst_n) begin irs <= 0; dr <= 0; end
    else case (s)
      CIR: irs <= 4'b0001; SHI: irs <= {tdi, irs[3:1]};
      CDR: dr <= (ir == I_ID) ? 32'h1D18_0001 : (ir == I_STAT) ? {27'b0, st} : 32'd0;
      SHD: if (ir == I_ID || ir == I_STAT) dr <= {tdi, dr[31:1]}; else if (ir == I_BIST) dr <= {16'b0, tdi, dr[15:1]}; else dr <= {31'b0, tdi};
      default: ; endcase
  always @(negedge tck or negedge trst_n) if (!trst_n) begin ir <= I_ID; tdo <= 0; tdo_oe <= 0; req <= 0; end
    else begin
      if (s == TLR) ir <= I_ID; else if (s == UIR) ir <= irs;
      tdo <= (s == SHI) ? irs[0] : dr[0]; tdo_oe <= (s == SHI) || (s == SHD);
      if (ack_t) req <= 0; else if (s == UDR && ir == I_BIST && dr[15:0] == 16'hB157) req <= 1;
    end
  // 4-phase request to the system clock. Honoured only while the test_en pin is high.
  // The self-test runs on the gated core clock. So the start stays up until that clock has really ticked (core_on); a
  // one-clock pulse was lost while the core slept, and STATUS went on showing the old result. (Review finding R3-01)
  // A probe may stop TCK right after the scan, then req stays high for ever. After a warm reset that OLD request must not
  // start a second self-test: the first three clocks after reset only acknowledge, they never start. (Review finding R3-02)
  wire req_s; reg req_q; reg [2:0] arm;
  tech_sync2 u_rq(.clk(clk), .rst_n(rst_n), .d(req), .q(req_s)); tech_sync2 u_ak(.clk(tck), .rst_n(trst_n), .d(req_q), .q(ack_t));
  always @(posedge clk or negedge rst_n) if (!rst_n) begin req_q <= 0; arm <= 0; bist_start <= 0; end
    else begin req_q <= req_s; arm <= {arm[1:0], 1'b1};
      if (req_s & ~req_q & test_en_s & arm[2]) bist_start <= 1; else if (core_on) bist_start <= 0; end
endmodule
`default_nettype wire
