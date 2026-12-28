`timescale 1ns/1ps
// R3-04: TIMER, "software write wins over the tick". Writing one half in the clock where the low half wraps.
module R3_04; reg clk=0,rst_n=0,sel=0,we=0; reg [11:0] a=0; reg [31:0] d=0; wire [63:0] now; always #10 clk=~clk; integer early,bad=0;
 timer u(.clk(clk),.rst_n(rst_n),.sel(sel),.we(we),.a(a),.d(d),.q(),.irq(),.now(now));
 task wr(input [11:0] ad,input [31:0] v); begin sel=1;we=1;a=ad;d=v;@(negedge clk);sel=0;we=0;end endtask
 initial begin early=$test$plusargs("early"); repeat(4)@(negedge clk); rst_n=1; @(negedge clk); wr(12'h010,0);
  wr(12'h004,0); wr(12'h000,32'hFFFF_FFF0); while(now[31:0]!==(early?32'hFFFF_FFF8:32'hFFFF_FFFF)) @(negedge clk);
  wr(12'h004,5); $display("write HI=5 near the wrap: time %h",now); if(now[63:32]!==5||now[31:0]<32'hFFFF_FFF8) bad=1;       // 5:00000000 is 2^32 ticks in the past
  wr(12'h004,0); wr(12'h000,32'hFFFF_FFF0); while(now[31:0]!==(early?32'hFFFF_FFF8:32'hFFFF_FFFF)) @(negedge clk);
  wr(12'h000,7); $display("write LO=7 near the wrap: time %h",now); if(now!==64'd7) bad=bad+2;
  if(bad!=0) $fatal(1,"R3-04 the tick changed the half that was not written, cases %b",bad[1:0]); $display("PASS timer write wins"); $finish; end
endmodule
