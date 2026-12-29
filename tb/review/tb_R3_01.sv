`timescale 1ns/1ps
// R3-01: a JTAG self-test started while the core clock sleeps is lost. STATUS then still shows the PASS of an older run.
module R3_01; r3_fixture f(); integer awake; reg plant=0;
 always @(posedge f.cr) if(plant) f.dut.u_sram.g_bank[2].u_ram.mem[11'h123][9]=1'b1;   // cell stuck at 1
 initial begin awake=$test$plusargs("awake");
  f.dut.u_rom.mem[0]=32'h1000b0b7; // lui x1,DIAG
  f.dut.u_rom.mem[1]=32'h0180a103; // lw x2,0x18(x1)  MBIST_STAT
  f.dut.u_rom.mem[2]=32'h00217113; // andi x2,x2,2
  f.dut.u_rom.mem[3]=32'hfe010ce3; // beqz x2,-8
  f.dut.u_rom.mem[4]=32'h100020b7; // lui x1,PMU
  f.dut.u_rom.mem[5]=awake?32'h00000113:32'h00100113; // li x2,SLEEP_EN
  f.dut.u_rom.mem[6]=32'h0020a023; // sw x2,0(x1)
  f.dut.u_rom.mem[7]=32'h10500073; // wfi
  f.dut.u_rom.mem[8]=32'h0000006f;
  wait(f.dut.rst_n===1); f.tlr; f.ir(9); f.dr(16'hB157,16); repeat(10) f.c(0,0);
  if(f.dut.bbusy!==1) $fatal(1,"setup first run"); f.skip_to_last_word; wait(f.dut.bdone===1); // good memory, first run passes
  wait(f.dut.c_wfi===1); #2000; if(f.dut.core_en!==awake[0]) $fatal(1,"setup sleep");
  plant=1; f.ir(9); f.dr(16'hB157,16); repeat(20) f.c(0,0); f.ir(8); f.dr(0,32);
  $display("after the second start: STATUS sleep=%b fail=%b done=%b busy=%b",f.r[4],f.r[2],f.r[1],f.r[0]);
  if(f.r[0]!==1) $fatal(1,"R3-01 self-test never started, STATUS says done=%b fail=%b on a broken memory",f.r[1],f.r[2]);
  do f.dr(0,32); while(f.r[0]); f.dr(0,32); if(f.r[2:0]!==3'b110) $fatal(1,"R3-01 broken cell not reported %b",f.r[2:0]);
  repeat(20) @(negedge f.dut.clk); if(f.dut.core_en!==awake[0]) $fatal(1,"R3-01 core did not return to sleep");
  $display("PASS self-test ran and found the broken cell"); $finish; end
 initial begin #60ms $fatal(1,"timeout"); end
endmodule
