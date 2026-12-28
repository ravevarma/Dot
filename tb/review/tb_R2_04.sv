`timescale 1ns/1ps
module R2_04;
 fixture f();
 integer pulses=0;
 always @(posedge f.dut.clkc) if(f.dut.rst_n && f.dut.c_ret) pulses=pulses+1;
 initial begin
  // CSRRWI zero, minstret, 5 or control CSRRWI zero, mscratch, 5
  f.dut.u_rom.mem[0]=$test$plusargs("scratch")?32'h3402d073:32'hb022d073;
  f.dut.u_rom.mem[1]=32'h00700113; // addi x2,x0,7
  f.dut.u_rom.mem[2]=32'h0000006f; // loop
  wait(f.dut.rst_n && f.dut.c_insn && f.dut.c_adr==8);
  @(negedge f.dut.clkc);
  $display("retire pulses=%0d minstret=%0d x2=%0d",pulses,f.dut.u_cpu.minstret,f.dut.u_cpu.regs[2]);
  if(f.dut.u_cpu.regs[2]!==7 || f.dut.u_cpu.minstret!==($test$plusargs("scratch")?2:6))$fatal(1,"incorrect execution");
  if(pulses!=2)$fatal(1,"R2-04 missing retire pulse");
  $display("PASS retire interface");$finish;
 end
endmodule
