`timescale 1ns/1ps
module R2_02;
 fixture f();
 initial begin
  // Install trap handler at 0x40. It loops while DMA completes.
  f.dut.u_rom.mem[0]=32'h04000093; // li x1,64
  f.dut.u_rom.mem[1]=32'h30509073; // csrw mtvec,x1
  f.dut.u_rom.mem[2]=32'h1000a0b7; // lui x1,0x1000a
  f.dut.u_rom.mem[3]=32'h00010137; // lui x2,0x10
  f.dut.u_rom.mem[4]=32'h0020a223; // sw x2,4(x1) DST, SRC reset value 0
  f.dut.u_rom.mem[5]=32'h08000113; // li x2,128
  f.dut.u_rom.mem[6]=32'h0020a423; // sw x2,8(x1) LEN
  f.dut.u_rom.mem[7]=32'h00100113; // li x2,1
  f.dut.u_rom.mem[8]=32'h0020a623; // sw x2,12(x1) START
  f.dut.u_rom.mem[9]=$test$plusargs("startonly")?32'h00100113:32'h00300113;
  f.dut.u_rom.mem[10]=32'h0020a623; // illegal START while busy, with/without ABORT
  f.dut.u_rom.mem[11]=32'h0000006f;
  f.dut.u_rom.mem[16]=32'h0000006f;
  wait(f.dut.dact); wait(f.dut.u_cpu.mcause===7);
  if(f.dut.u_cpu.mepc!==40 || f.dut.u_cpu.mtval!==32'h1000a00c)$fatal(1,"wrong trap");
  wait(!f.dut.dact); @(negedge f.dut.clkc);
  $display("store fault mcause=7 mtval=%h bytes=%d done=%b error=%b code=%d",
    f.dut.u_cpu.mtval,f.dut.u_dma.cnt,f.dut.u_dma.done,f.dut.u_dma.err,f.dut.u_dma.code);
  if(f.dut.u_dma.cnt!==128 || f.dut.u_dma.done!==1 || f.dut.u_dma.err!==0)
    $fatal(1,"R2-02 rejected store aborted DMA");
  $display("PASS rejected command had no effect");$finish;
 end
endmodule
