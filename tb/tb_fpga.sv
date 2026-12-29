// tb_fpga.sv : the FPGA top with its own boot memory and demo program, seen only through the serial port and the LEDs, as on a real board.
`timescale 1ns/1ps
module tb_fpga; reg cr = 0, ca = 0, co = 0, good = 0, rx = 1; wire tx, tdo; wire [7:0] led; tri1 scl, sda; always #10 cr = ~cr; always #10.833 ca = ~ca; always #480 co = ~co;
  dot180_fpga dut(.clk_ref(cr), .clk_alt(ca), .clk_aon(co), .good(good), .uart_tx(tx), .uart_rx(rx), .led(led), .i2c_scl(scl), .i2c_sda(sda), .tck(1'b0), .tms(1'b1), .tdi(1'b1), .tdo(tdo), .test_en(1'b0));
  // serial receiver, 115200 baud. "pat" is compared while the characters arrive.
  reg [7:0] b; reg [31:0] last4 = 0; reg [8*24-1:0] pat = 0, win = 0; integer len = 0, i, edges = 0; reg hit = 0, failtext = 0;
  always @(negedge tx) if (good) begin #4340; if (!tx) begin for (i = 0; i < 8; i++) begin #8680; b[i] = tx; end #8680; if (!tx) $fatal(1, "CHECKER serial frame"); $write("%c", b); if (b == 10) $fflush;
      win = {win[8*23-1:0], b}; if (len > 0 && ((win ^ pat) & ~({192{1'b1}} << (8 * len))) == 0) hit = 1; if (win[31:0] == "FAIL" || win[31:0] == "trap") failtext = 1; end end
  always @(led[0]) edges++;
  task key(input [7:0] c); integer j; begin rx = 0; #8680; for (j = 0; j < 8; j++) begin rx = c[j]; #8680; end rx = 1; #8680; end endtask
  task need(input [8*24-1:0] s, input integer n, input integer ms); integer t; begin pat = s; len = n; hit = 0; for (t = 0; t < ms * 10 && !hit; t++) #100000; if (!hit) $fatal(1, "CHECKER never printed %0s", s); if (failtext) $fatal(1, "CHECKER fail text"); len = 0; end endtask
  task ask(input [7:0] c, input [8*24-1:0] s, input integer n, input integer ms); fork key(c); need(s, n, ms); join endtask
  initial begin #3000 good = 1; need("SELF-CHECK PASSED", 17, 200); need("others echo", 11, 60); #2000000; ask("Q", "Q", 1, 5); ask("z", "slept and woke", 14, 500); #5000000; ask("c", "on clock 1", 10, 60); #2000000; ask("c", "on clock 0", 10, 60); #2000000;
    ask("r", "reset cause 00000008", 20, 200); need("SELF-CHECK PASSED", 17, 200); need("others echo", 11, 60); #2000000; ask("m", "memory test", 11, 20); for (i = 0; i < 400 && dut.u_core.u_diag.s0 !== 32'h600D0000; i++) #100000;
    if (dut.u_core.u_diag.s0 !== 32'h600D0000) $fatal(1, "CHECKER memory test %h", dut.u_core.u_diag.s0); if (edges < 2) $fatal(1, "CHECKER leds"); $display("\nPASS FPGA top: boot, self-check, echo, sleep, clock change, software reset, memory test"); $finish; end
endmodule
