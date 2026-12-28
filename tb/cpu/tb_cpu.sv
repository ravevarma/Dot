// tb_cpu.sv : CPU alone with a 256 KB memory at 0x80000000 and random wait states. +bin=hex +tohost=hexaddr +sig=N
`timescale 1ns/1ps
module tb_cpu; reg clk = 0, rst = 1; always #5 clk = ~clk; wire req, we; wire [31:0] ad, wd; wire [3:0] st; reg ack = 0, err = 0; reg [31:0] rd = 0; reg [31:0] m [0:65535]; string f; reg [31:0] th; integer w, i, sig, cyc = 0;
  dot180_cpu #(.RESET_PC(32'h80000000)) u(.clk(clk), .rst(rst), .req(req), .we(we), .addr(ad), .wdata(wd), .wstrb(st), .ack(ack), .err(err), .rdata(rd), .irq_soft(1'b0), .irq_timer(1'b0), .irq_ext(1'b0), .mtime(64'b0), .insn(), .wfi(), .retire());
  initial begin for (i = 0; i < 65536; i++) m[i] = 0; if (!$value$plusargs("bin=%s", f)) $fatal(1); $readmemh(f, m); if (!$value$plusargs("tohost=%h", th)) th = 32'h80001000; if (!$value$plusargs("sig=%d", sig)) sig = 0; w = 0; repeat (4) @(negedge clk); rst = 0; end
  always @(posedge clk) begin ack <= 0; err <= 0; cyc++; if (!rst && req && !ack) begin if (w > 0) w = w - 1; else begin ack <= 1; w = $urandom % 3; if (ad[31:18] != 14'h2000) err <= 1; else begin rd <= m[ad[17:2]]; if (we) for (i = 0; i < 4; i++) if (st[i]) m[ad[17:2]][8*i +: 8] = wd[8*i +: 8]; end
      if (we && ad == th) begin if (wd == 1) begin if (sig > 0) for (i = 0; i < sig; i++) $display("SIG %h", m[16'h4000 + i]); $display("PASS"); $finish; end else begin $display("FAIL sub-test %0d", wd >> 1); $fatal(1); end end end end
    if (cyc > 2000000) begin $display("FAIL timeout"); $fatal(1); end end
endmodule
