// tb_tap.sv : JTAG TAP against an independent model written from the IEEE 1149.1 state names. Random TMS and TDI, random pauses,
// random status. Checks TDO, TDO enable, that TDO moves only after the falling edge, and that ONLY key + instruction + test_en start MBIST.
`timescale 1ns/1ps
module tb_tap; reg tck = 0, por = 1, tms = 1, tdi = 0, clk = 0, rst_n = 0, te = 1; wire tdo, oe, go; reg [4:0] st = 0; always #7 clk = ~clk;
  jtag_tap u(.tck(tck), .por_n(por), .scan_mode(1'b0), .tms(tms), .tdi(tdi), .tdo(tdo), .tdo_oe(oe), .clk(clk), .rst_n(rst_n), .test_en_s(te), .core_on(1'b1), .status(st), .bist_start(go));
  reg [23:0] s = "TLR"; reg [3:0] ir = 1, irs = 0; reg [31:0] sh = 0; integer len = 1, n, seed, starts = 0, want = 0, shifts = 0, ids = 0, i; reg md = 0, moe = 0, chk = 0, pend = 0; reg [4:0] sts = 0;
  function [23:0] nx(input [23:0] x, input m); case (x) "TLR": nx = m ? "TLR" : "RTI"; "RTI", "UDR", "UIR": nx = m ? "SDS" : "RTI"; "SDS": nx = m ? "SIS" : "CDR"; "SIS": nx = m ? "TLR" : "CIR"; "CDR", "SDR": nx = m ? "E1D" : "SDR"; "CIR", "SIR": nx = m ? "E1I" : "SIR";
    "E1D": nx = m ? "UDR" : "PDR"; "E1I": nx = m ? "UIR" : "PIR"; "PDR": nx = m ? "E2D" : "PDR"; "PIR": nx = m ? "E2I" : "PIR"; "E2D": nx = m ? "UDR" : "SDR"; "E2I": nx = m ? "UIR" : "SIR"; endcase endfunction
  always @(posedge clk) if (go) starts++;
  always @(tdo or oe) if (chk && tck !== 0) $fatal(1, "CHECKER tdo moves while tck is high");
  task model_rise; begin case (s) "CDR": begin len = ir == 1 || ir == 8 ? 32 : ir == 9 ? 16 : 1; sh = ir == 1 ? 32'h1D180001 : ir == 8 ? {27'b0, sts} : 0; if (ir == 1) ids++; end
      "SDR": begin shifts++; sh = sh >> 1; sh[len-1] = tdi; end "CIR": irs = 1; "SIR": irs = {tdi, irs[3:1]}; endcase s = nx(s, tms); end endtask
  task model_fall; begin if (s == "TLR") ir = 1; if (s == "UIR") ir = irs; if (s == "UDR" && ir == 9 && sh[15:0] == 16'hB157) pend = 1; moe = s == "SDR" || s == "SIR"; md = s == "SIR" ? irs[0] : sh[0]; end endtask
  task tick(input m, input d); begin tms = m; tdi = d; #(20 + $urandom % 40); if (tdo !== md && moe || oe !== moe) $fatal(1, "CHECKER tap state %s ir %h tdo %b want %b oe %b want %b", s, ir, tdo, md, oe, moe); tck = 1; model_rise; #(20 + $urandom % 40); tck = 0; model_fall; #1; end endtask
  task quiet; begin repeat (12) tick(0, 0); if (pend && te) want++; pend = 0; if (starts != want) $fatal(1, "CHECKER starts %0d want %0d", starts, want); end endtask
  initial begin if (!$value$plusargs("seed=%d", seed)) seed = 1; n = $urandom(seed); #1 por = 0; #50 por = 1; #50 rst_n = 1; repeat (8) begin tms = 1; #30 tck = 1; #30 tck = 0; end #1; s = "TLR"; ir = 1; md = tdo; moe = oe; chk = 1;
    for (n = 0; n < 60000; n++) begin
      if (n % 50 == 0) begin // from any state five TMS ones give Test-Logic-Reset, then a directed command half of the time
        repeat (5) tick(1, $urandom); if (s != "TLR") $fatal(1, "model"); tick(0, 0); quiet; st = $urandom; repeat (4) tick(0, 0); sts = st; te = $urandom % 4 != 0;
        if ($urandom % 2) begin reg [3:0] c; reg [15:0] k; c = $urandom % 3 ? 4'd9 : $urandom; k = $urandom % 3 ? 16'hB157 : $urandom; tick(1,0); tick(1,0); tick(0,0); tick(0,0); for (i = 0; i < 4; i++) tick(i == 3, c[i]); tick(1,0); tick(0,0);
          tick(1,0); tick(0,0); tick(0,0); for (i = 0; i < 16; i++) begin if (i == 7) begin tick(1, k[7]); repeat ($urandom % 4) tick(0, $urandom); tick(0, $urandom); tick(1, $urandom); tick(0, $urandom); end else tick(i == 15, k[i]); end tick(1,0); tick(0,0); quiet; end end
      tick($urandom % 100 < 35, $urandom); if (s == "UDR" && pend) begin tick(0, 0); quiet; end end
    if (shifts < 5000 || want < 100 || ids < 100) $fatal(1, "CHECKER coverage %0d %0d %0d", shifts, want, ids); $display("PASS TAP: %0d data shifts, %0d ID reads, %0d self-test starts, none unwanted", shifts, ids, want); $finish; end
endmodule
