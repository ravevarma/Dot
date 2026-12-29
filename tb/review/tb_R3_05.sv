`timescale 1ns/1ps
// R3-05: the ROM service at 0x10 (memory self-test) is entered by a program whose timer interrupt is enabled. Uses the REAL boot ROM.
module R3_05; r3_fixture f(); integer quiet,i; reg [31:0] p[0:15]; reg hit=0;
 initial begin quiet=$test$plusargs("nointerrupt"); force f.dut.u_crg.cause=4'b1000;      // warm start of a program already in SRAM
  p[0]=32'h000102b7; p[1]=32'h10028293; p[2]=32'h30529073;   // mtvec = 0x10100 (a handler in SRAM, as every program has)
  p[3]=32'h100080b7; p[4]=32'h3e800113; p[5]=32'h0020a423; p[6]=32'h0000a623;     // compare = 1000 us
  p[7]=32'h08000113; p[8]=quiet?32'h00000013:32'h30411073; p[9]=32'h30046073;       // mie.MTIE, mstatus.MIE
  p[10]=32'h01000113; p[11]=32'h00010067;                       // jump to 0x10
  for(i=0;i<12;i=i+1) f.dut.u_sram.g_bank[0].u_ram.mem[i]=p[i]; f.dut.u_sram.g_bank[0].u_ram.mem[64]=32'h30200073;
  begin : sums reg [31:0] s,t; s=1;t=0; for(i=0;i<12;i=i+1) begin s=s+p[i]; t=t+s; end
   f.dut.u_sram.g_bank[3].u_ram.mem[2040]=32'h5741524D; f.dut.u_sram.g_bank[3].u_ram.mem[2041]=48; f.dut.u_sram.g_bank[3].u_ram.mem[2042]=s; f.dut.u_sram.g_bank[3].u_ram.mem[2043]=t; end
  wait(f.dut.bbusy===1); $display("self-test started by the ROM service"); wait(f.dut.irq_t===1); repeat(400) @(negedge f.dut.clk);
  wait(f.dut.bdone===1); repeat(400) @(negedge f.dut.clk);
  $display("SCRATCH0=%h mcause=%h pc=%h",f.dut.u_diag.s0,{f.dut.u_cpu.mcause},f.dut.u_cpu.pc);
  if(f.dut.u_diag.s0!==32'h600D0000) $fatal(1,"R3-05 the self-test service never reported its result"); $display("PASS ROM service"); $finish; end
 initial begin #12ms $fatal(1,"timeout"); end
endmodule
