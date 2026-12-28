// fv_intc.v : a claim never returns a source that is disabled, not pending or already in service.
module fv_intc(input clk, input sel, we, input [11:0] a, input [31:0] w, input [8:1] src);
  reg [1:0] b = 0; always @(posedge clk) if (b != 3) b <= b + 1; wire rst_n = b > 1; wire [31:0] iq; wire [8:1] pend; wire irq; intc i(clk, rst_n, sel, we, a, w, iq, src, pend, irq);
  reg [8:1] en = 0, sv = 0; always @(posedge clk) if (!rst_n) begin en <= 0; sv <= 0; end else if (sel) begin       // independent shadow
    if (we && a == 12'h004) en <= w[8:1]; if (we && a == 12'h014 && w[3:0] >= 1 && w[3:0] <= 8) sv[w[3:0]] <= 0; if (!we && a == 12'h010 && iq != 0) sv[iq[3:0]] <= 1; end
  always @(posedge clk) if (b == 3 && a == 12'h010) begin assert (iq <= 8); if (iq != 0) assert (pend[iq[3:0]] && en[iq[3:0]] && !sv[iq[3:0]]); end
endmodule
