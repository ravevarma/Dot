`timescale 1ns/1ps
module R2_01;
  localparam NS = 14; reg clk = 0, rst_n = 0; always #5 clk = ~clk;
  reg [1:0] req = 0, we = 0, insn = 0; reg [63:0] adr = 0, dat = 0; reg [7:0] sel = 0; wire [1:0] ack; wire err; wire [31:0] rdt;
  wire [NS-1:0] stb; wire swe; wire [31:0] sadr, sdat; wire [3:0] ssel; reg [NS-1:0] sack = 0, serr = 0; reg [NS*32-1:0] srdt = 0; wire busy;
  wire [31:0] ea; wire ev, em, ew; wire [2:0] ec; reg eclr = 0; wire [NS-1:0] quar; reg [NS-1:0] qclr = 0;
  bus_interconnect dut(.clk(clk), .rst_n(rst_n), .m_req(req), .m_we(we), .m_insn(insn), .m_adr(adr), .m_dat(dat), .m_sel(sel), .m_ack(ack), .m_err(err), .m_rdt(rdt), .s_stb(stb), .s_we(swe), .s_adr(sadr), .s_dat(sdat), .s_sel(ssel),
    .s_ack(sack), .s_err(serr), .s_rdt(srdt), .busy(busy), .e_adr(ea), .e_valid(ev), .e_mst(em), .e_we(ew), .e_cause(ec), .e_clr(eclr), .quar(quar), .q_clr(qclr));
  // A times out on SRAM. Its only response comes while a ROM read B is silent.
  // No software clear, no held ACK and no access to two slaves by one master.
  initial begin
    repeat(3) @(negedge clk); rst_n=1;sel=15;adr='h10000;req=1;
    wait(ack[0]); @(negedge clk);
    if(err!==1 || quar!==2 || ec!==5) $fatal(1,"setup SRAM");
    req=0;@(negedge clk); adr=0;req=1;
    wait(stb[0]); repeat(63) @(negedge clk);
    if(!$test$plusargs("early")) @(negedge clk);
    if(stb!==1 || ack!==0) $fatal(1,"setup ROM");
    sack=2; @(negedge clk); sack=0;
    if($test$plusargs("early")) @(negedge clk);
    if(ack!==1 || err!==1) $fatal(1,"ROM timeout absent");
    $display("quarantine=%h expected 0001",quar);
    req=0; @(negedge clk); adr='h10004; req=1;
    wait(stb[1]||ack[0]); @(negedge clk);
    if(stb!==2 || quar!==1) $fatal(1,"R2-01 drained SRAM still blocked");
    sack=2; srdt[63:32]=123; @(negedge clk);
    if(ack!==1 || err!==0 || rdt!==123) $fatal(1,"bad retry");
    $display("PASS SRAM retry");$finish;
  end
  initial #4000 $fatal(1,"timeout");
endmodule
