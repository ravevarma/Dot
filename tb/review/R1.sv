// DOT-180 review of 13bb997b3ab353ce1eb34826660d98923fb4fd53
// From repo root run iverilog -g2012 -s tb_review -o review DOT180_R1.sv rtl/crg_cdc_unit.v rtl/tech_cells.v rtl/cdc_lib.v 
// Then run vvp review. Nonzero exit means at least one written timing requirement failed.
`timescale 1ns/1ps
module tb_review;
reg refc=0,alt=0,aon=0,por=1;
always #10 refc=~refc;
always #11 alt=~alt;
always #500 aon=~aon;
reg w=0; reg [11:0] a;reg [31:0] data;
wire clk,rst,ar,err,warn;
crg_cdc_unit u(.clk_ref(refc),.clk_alt(alt),.clk_aon(aon),.por_n(por),.scan_mode(1'b0),.core_en(1'b1),.clk_free(clk),.rst_n(rst),.rst_por_n_aon(ar),.crg_sel(1'b0),.crg_we(1'b0),.crg_a(12'd0),.wdata(data),.wdt_sel(w),.wdt_we(w),.wdt_a(a),.wdt_err(err),.wdt_warn(warn));
integer tick=0,base,failures=0; time start;
always @(posedge aon) tick=tick+1;
task wr(input [11:0] off,input [31:0] d); begin
 @(negedge clk); a=off;data=d;w=1; #1 if(err) $fatal;
 @(negedge clk);w=0;
end endtask
initial begin
 #1 por=0; #10000 por=1; wait(rst); #5000;
 @(negedge aon); #1 por=0; start=$time; base=tick; $display("POR at %0d",$time); #100 por=1;
 @(posedge rst); if ($time-start<8000) begin $display("R1-01 reset width %0d ns, expected at least 8000 ns",$time-start); failures=failures+1;end #1 $display("rst_n high sampled %0d AON elapsed %d aon_rst_n %b",$time,tick-base,ar);
 repeat(6) @(posedge aon);
 wr(0,100); wait(!u.busy_n);wait(u.busy_n);wr(4,1);
 @(posedge u.run); #1 base=tick; $display("run at tick %d cnt %d",base,u.cnt);
 @(posedge warn); if(tick-base!=50) begin $display("R1-02 half-time expected 50 ticks");failures=failures+1;end $display("warn after %d",tick-base);
 @(posedge u.expired); if(tick-base!=100) begin $display("R1-02 timeout expected 100 ticks"); failures=failures+1; end $display("expired after %d",tick-base);
 @(negedge rst); $display("reset after %d",tick-base); if(failures) $fatal(1,"%0d timing mismatches",failures); $finish;
end
initial #200000 $fatal;
endmodule
