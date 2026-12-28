`timescale 1ns/1ps
// Observe an actual CSR read at the decode sample edge. Count elapsed cycles
// independently after the software write. No internal state is forced.
module R2_05;
 fixture f();
 integer ticks=0;
 reg [63:0] model;
 reg [31:0] expected;
 initial begin
  f.dut.u_rom.mem[0]=$test$plusargs("earlier")?32'hffa00093:32'hff900093; // -6 or -7
  f.dut.u_rom.mem[1]=32'hb0009073; // csrw mcycle,x1
  f.dut.u_rom.mem[2]=$test$plusargs("low")?32'hb0002173:32'hb8002173; // csrr x2,mcycle[h]
  f.dut.u_rom.mem[3]=32'h0000006f;
  wait(f.dut.rst_n && f.dut.u_cpu.pc===8);
  @(negedge f.dut.clkc);
  model=$test$plusargs("earlier")?64'hfffffffa:64'hfffffff9;
  if(f.dut.u_cpu.mcycle!==model)$fatal(1,"setup");
  while(f.dut.u_cpu.state!==2)begin
    @(negedge f.dut.clkc);ticks=ticks+1; model=model+1;
  end
  expected=$test$plusargs("low")?model[31:0]:model[63:32];
  wait(f.dut.c_insn && f.dut.c_adr==12);@(negedge f.dut.clkc);
  $display("ticks=%0d decode model=%h expected=%h x2=%h",ticks,model,expected,f.dut.u_cpu.regs[2]);
  if(f.dut.u_cpu.regs[2]!==expected)$fatal(1,"R2-05 stale counter half");
  $display("PASS counter sample");$finish;
 end
endmodule
