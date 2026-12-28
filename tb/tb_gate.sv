// tb_gate.sv : pins only, because a gate netlist has no names inside. Success = the self-test prints its whole story.
`timescale 1ns/1ps
module tb_gate; reg cr = 0, ca = 0, co = 0, por = 1, run = 1, rx = 1; wire tx, sck, cs, mo, mi, scl, sda, tdo; wire [3:0] gl, gh; string got = ""; localparam BIT = 434 * 20.0;
  always #10 cr = ~cr; always #13.7 if (run) ca = ~ca; always #500 co = ~co; pullup(scl); pullup(sda); assign gh = gl; flash_model fl(sck, cs, mo, mi); i2c_target tg(scl, sda);
  soc_top dut(.CLK_REF(cr), .CLK_ALT(ca), .CLK_AON(co), .POR_N(por), .TEST_EN(1'b0), .SCAN_MODE(1'b0), .TCK(1'b0), .TMS(1'b1), .TDI(1'b0), .TDO(tdo), .UART_TX(tx), .UART_RX(rx), .SPI_SCK(sck), .SPI_CS_N(cs), .SPI_MOSI(mo), .SPI_MISO(mi), .I2C_SCL(scl), .I2C_SDA(sda), .GPIO({gh, gl}));
  reg [7:0] c; integer i, w = 0; initial begin #15 por = 0; #3000 por = 1; end
  task send(input [7:0] v); begin rx = 0; #(BIT); for (int k = 0; k < 8; k++) begin rx = v[k]; #(BIT); end rx = 1; end endtask
  always @(negedge tx) if ($realtime > 5000) begin #(BIT * 0.5); if (tx == 0) begin for (i = 0; i < 8; i++) begin #(BIT); c[i] = tx; end #(BIT); got = {got, string'(c)}; $write("%c", c); if (c == "?") send("R"); if (c == "W") begin w++; if (w == 2) begin #3000000 run = 0; end end
    if (got.len() >= 7) begin if (got == "KA?WWWP") $display("\nPASS gate netlist printed %s at %0.1f ms", got, $realtime / 1e6); else $display("\nFAIL gate netlist printed %s", got); $finish; end end end
  initial begin #200ms; $display("\nFAIL timeout, printed %s", got); $finish; end
endmodule
