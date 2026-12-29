`timescale 1ns/1ps
// R3-03: UART receiver at the smallest legal divider. The sender differs by at most 1 % and has any phase.
module R3_03; reg clk=0,rst_n=0,sel=0,we=0; reg [11:0] a=0; reg [31:0] d=0; wire [31:0] q; reg rx=1; always #10 clk=~clk;
 uart u(.clk(clk),.rst_n(rst_n),.sel(sel),.we(we),.a(a),.d(d),.q(q),.bad(),.irq_rx(),.irq_tx(),.tx(),.rx(rx));
 integer dv,e,k,n,bad,tot=0; reg [7:0] b; realtime bt;
 task io(input w,input [11:0] ad,input [31:0] v); begin @(negedge clk); sel=1;we=w;a=ad;d=v; #1; end endtask
 initial begin if(!$value$plusargs("div=%d",dv)) dv=4; repeat(4)@(negedge clk); rst_n=1; io(1,12'h010,dv); @(negedge clk) sel=0; #1000;
  for(e=-10;e<=10;e=e+5) begin bad=0; bt=dv*20.0*(1.0+e/1000.0);
   for(n=0;n<400;n=n+1) begin b=$urandom; #(($urandom%2000)/100.0); rx=0; #(bt); for(k=0;k<8;k=k+1) begin rx=b[k]; #(bt); end rx=1; #(bt*2+200);
    io(0,12'h008,0); if(q[4:2]!==3'b001) bad=bad+1; else begin io(0,12'h004,0); if(q!=={24'b0,b}) bad=bad+1; end
    @(negedge clk) sel=0; io(1,12'h018,3); @(negedge clk) sel=0; do begin io(0,12'h004,0); @(negedge clk) sel=0; #1; a=12'h008; #1; end while(q[2]); end
   $display("DIV %0d, sender bit time %+0.1f %%: %0d of 400 bytes wrong",dv,e/10.0,bad); tot=tot+bad; end
  if(tot!=0) $fatal(1,"R3-03 %0d of 2000 bytes received wrong at DIV %0d",tot,dv); $display("PASS uart receive at DIV %0d",dv); $finish; end
endmodule
