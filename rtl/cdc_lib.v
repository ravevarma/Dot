// cdc_lib.v : the only approved ways to cross between clocks or resets.
`default_nettype none
// Reset: goes active at once, even with a dead clock; goes inactive in step with the clock.
module cdc_reset(input wire clk, input wire arst_n, input wire bypass, output wire rst_n);
  (* keep *) reg [1:0] s;
  always @(posedge clk or negedge arst_n) if (!arst_n) s <= 2'b00; else s <= {s[0], 1'b1};
  assign rst_n = bypass ? arst_n : s[1];      // bypass only in scan mode: pin-controlled reset
endmodule
// Bundle of W bits. The bits do NOT pass through synchronisers. They are frozen in "hold" while one
// request bit crosses, so the receiver samples them only when they have been stable for >= 2 of
// its clocks. New data is refused (ready = 0) until the acknowledge returns.
module cdc_handshake #(parameter W = 8)(
  input wire sclk, input wire srst_n, input wire svalid, input wire [W-1:0] sdata, output wire sready,
  input wire dclk, input wire drst_n, output reg dvalid, output reg [W-1:0] ddata);
  reg req, ack; reg [W-1:0] hold;
  wire req_d, ack_s; reg seen;
  tech_sync2 u_req(.clk(dclk), .rst_n(drst_n), .d(req), .q(req_d));
  tech_sync2 u_ack(.clk(sclk), .rst_n(srst_n), .d(ack), .q(ack_s));
  assign sready = (req == ack_s);
  always @(posedge sclk or negedge srst_n)
    if (!srst_n) begin req <= 1'b0; hold <= {W{1'b0}}; end
    else if (svalid && sready) begin req <= ~req; hold <= sdata; end
  always @(posedge dclk or negedge drst_n)
    if (!drst_n) begin ack <= 1'b0; seen <= 1'b0; dvalid <= 1'b0; ddata <= {W{1'b0}}; end
    else begin
      dvalid <= 1'b0; ack <= req_d; seen <= req_d;
      if (req_d != seen) begin dvalid <= 1'b1; ddata <= hold; end
    end
endmodule
`default_nettype wire
