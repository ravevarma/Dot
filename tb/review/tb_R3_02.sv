`timescale 1ns/1ps
// R3-02: probe stops TCK after the scan (normal for USB probes). A later warm reset then starts the self-test AGAIN and erases SRAM.
module R3_02; r3_fixture f(); integer control,n=0; reg seen=0;
 initial begin control=$test$plusargs("tckruns");
  f.dut.u_rom.mem[0]=32'h100010b7; // lui x1,CRG
  f.dut.u_rom.mem[1]=32'h0100a103; // lw x2,0x10(x1) cause
  f.dut.u_rom.mem[2]=32'h00817113; // andi x2,x2,8
  f.dut.u_rom.mem[3]=32'h02011263; // bnez x2,+36 -> after the software reset only idle
  f.dut.u_rom.mem[4]=32'h1000b1b7; // lui x3,DIAG
  f.dut.u_rom.mem[5]=32'h0181a103; // lw x2,0x18(x3)
  f.dut.u_rom.mem[6]=32'h00117113; // andi x2,x2,1 busy
  f.dut.u_rom.mem[7]=32'hfe010ce3; // beqz x2,-8
  f.dut.u_rom.mem[8]=32'h00006137; // lui x2,0x6
  f.dut.u_rom.mem[9]=32'hafe10113; // addi x2,x2,-0x502 -> 0x5AFE
  f.dut.u_rom.mem[10]=32'h0020aa23;// sw x2,0x14(x1) software reset
  f.dut.u_rom.mem[11]=32'h0000006f; f.dut.u_rom.mem[12]=32'h0000006f;
  wait(f.dut.rst_n===1); f.tlr; f.ir(9); f.dr(16'hB157,16); if(control) repeat(12) f.c(0,0);   // else TCK stays quiet from here on
  wait(f.dut.bbusy===1); wait(f.dut.rst_n===0); wait(f.dut.rst_n===1);
  repeat(400) begin @(negedge f.dut.clk); if(f.dut.bbusy) seen=1; end
  if(f.dut.u_crg.cause!==4'b1000) $fatal(1,"setup cause");
  if(seen) $fatal(1,"R3-02 self-test restarted by a warm reset without a new JTAG command");
  // a new command must still work
  repeat(12) f.c(0,0); f.dr(16'hB157,16); repeat(12) f.c(0,0); if(f.dut.bbusy!==1) $fatal(1,"R3-02 a new command is ignored");
  $display("PASS one command, one self-test"); $finish; end
 initial begin #5ms $fatal(1,"timeout"); end
endmodule
