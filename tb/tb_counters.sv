// tb_counters.sv : cycle and instret against plain 64-bit counters, compared in EVERY clock, with random writes close to
// the wrap of the low half. Also: one retire pulse per finished instruction. Grew out of R2-04 and R2-05.
`timescale 1ns/1ps
module tb_counters; reg clk = 0, rst = 1; always #5 clk = ~clk; wire req, we, ret; wire [31:0] ad, wd; reg ack = 0; reg [31:0] rd = 0; reg [31:0] m [0:4095]; integer i, seed, w = 0;
  dot180_cpu #(.RESET_PC(0)) u(.clk(clk), .rst(rst), .req(req), .we(we), .addr(ad), .wdata(wd), .wstrb(), .ack(ack), .err(1'b0), .rdata(rd), .irq_soft(1'b0), .irq_timer(1'b0), .irq_ext(1'b0), .mtime(64'b0), .insn(), .wfi(), .irq_wake(), .retire(ret));
  reg [11:0] c [0:3]; initial begin c[0] = 12'hB00; c[1] = 12'hB80; c[2] = 12'hB02; c[3] = 12'hB82; if (!$value$plusargs("seed=%d", seed)) seed = 1; i = $urandom(seed);
    // program: addi x1,x0,small negative ; csrrw/s/c counter,x1 ; then a few harmless instructions or counter reads. All legal, none jumps.
    for (i = 0; i < 4096; i++) case ($urandom % 8) 0, 1: m[i] = {-12'($urandom % 40 + 1), 5'd0, 3'd0, 5'd1, 7'h13}; 2: m[i] = {c[$urandom % 4], 5'd1, 3'd1, 5'd0, 7'h73}; 3: m[i] = {c[$urandom % 4], 5'd1, 3'($urandom % 2 + 2), 5'd2, 7'h73}; 4: m[i] = {c[$urandom % 4], 5'($urandom % 32), 3'd5, 5'd3, 7'h73}; default: m[i] = {c[$urandom % 4], 5'd0, 3'd2, 5'd4, 7'h73}; endcase
    m[0] = {-12'd3, 5'd0, 3'd0, 5'd1, 7'h13};      // x1 gets a value before anything uses it
    repeat (4) @(negedge clk); rst = 0; end
  always @(posedge clk) begin ack <= 0; if (!rst && req && !ack) begin if (w != 0) w = w - 1; else begin ack <= 1; rd <= m[ad[13:2]]; w = $urandom % 4; end end end
  // reference: ordinary 64-bit arithmetic
  reg [63:0] rc = 0, ri = 0; wire ex = u.state == 3 && u.op == 7'h73 && !u.ill_q && u.csr_wr; reg own = 0; integer n = 0, wraps = 0, pulses = 0, fin = 0, reads = 0; reg [31:0] want; reg chk = 0; reg [31:0] pc0 = 0;
  always @(posedge clk) if (rst) begin rc = 0; ri = 0; end else begin
    if (u.mcycle !== rc) begin $display("FAIL cycle %h want %h", u.mcycle, rc); $fatal(1, "CHECKER cycle"); end if (u.minstret !== ri) begin $display("FAIL instret %h want %h", u.minstret, ri); $fatal(1, "CHECKER instret"); end
    if (u.state == 2) begin want = u.csr == 12'hB00 ? rc[31:0] : u.csr == 12'hB80 ? rc[63:32] : u.csr == 12'hB02 ? ri[31:0] : ri[63:32]; end
    if (u.state == 3 && u.op == 7'h73) begin reads++; if (u.csr_rq !== want) begin $display("FAIL read %h got %h want %h", u.csr, u.csr_rq, want); $fatal(1, "CHECKER read"); end end
    if (u.state == 3) fin++; if (ret) pulses++; if (fin - pulses > 1 || pulses > fin) $fatal(1, "CHECKER retire pulses %0d finished %0d", pulses, fin);
    if (&rc[31:0] || (&ri[31:0] && ret)) wraps++; n++;
    if (ret && !own) ri = ri + 1; own = 0;
    if (ex && u.csr == 12'hB00) rc = {rc[63:32], u.csr_w}; else if (ex && u.csr == 12'hB80) rc = {u.csr_w, rc[31:0]}; else rc = rc + 1;
    if (ex && u.csr == 12'hB02) begin ri = {ri[63:32], u.csr_w}; own = 1; end if (ex && u.csr == 12'hB82) begin ri = {u.csr_w, ri[31:0]}; own = 1; end
    if (n == 300000) begin if (wraps < 200 || reads < 5000) $fatal(1, "CHECKER coverage"); $display("PASS counters: %0d clocks compared, %0d wraps, %0d counter reads, %0d retire pulses", n, wraps, reads, pulses); $finish; end end
endmodule
