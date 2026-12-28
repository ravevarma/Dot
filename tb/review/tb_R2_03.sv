`timescale 1ns/1ps
module R2_03;
 fixture f();
 integer enabled;
 initial begin
  enabled=$test$plusargs("enabled");
  f.dut.u_rom.mem[0]=32'h100020b7; // lui x1,0x10002 (PMU)
  f.dut.u_rom.mem[1]=32'h00100113; // li x2,1
  f.dut.u_rom.mem[2]=32'h0020a023; // sw x2,0(x1)
  f.dut.u_rom.mem[3]=32'h100080b7; // lui x1,0x10008 (timer)
  f.dut.u_rom.mem[4]=32'h01000113; // li x2,16
  f.dut.u_rom.mem[5]=32'h0020a423; // sw x2,8(x1)
  f.dut.u_rom.mem[6]=32'h0000a623; // sw zero,12(x1)
  f.dut.u_rom.mem[7]=32'h08000113; // li x2,128
  f.dut.u_rom.mem[8]=enabled ? 32'h30411073 : 32'h30401073; // csrw mie,x2 or zero
  f.dut.u_rom.mem[9]=32'h10500073; // wfi
  f.dut.u_rom.mem[10]=32'h0000006f;
  wait(f.dut.rst_n && f.dut.core_en===0);
  wait(f.dut.irq_t===1);repeat(8)@(negedge f.dut.clk);
  $display("MTIE=%b mask=%h core_en=%b WFI=%b WAKE_STAT.CPU_IRQ=%b sleeps=%d",
    f.dut.u_cpu.mie_t,f.dut.u_pmu.mask,f.dut.core_en,f.dut.c_wfi,f.dut.u_pmu.wirq,f.dut.u_pmu.cnt);
  if(f.dut.u_cpu.mie_t!==enabled[0] || f.dut.u_pmu.mask!==0 || f.dut.irq_e!==0)$fatal(1,"setup IRQ");
  if(f.dut.u_pmu.wirq!==enabled[0]) $fatal(1,"R2-03 wrong enabled interrupt wake record");
  $display("PASS wake status");$finish;
 end
endmodule
