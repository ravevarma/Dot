#!/usr/bin/env python3
"""skew.py IN OUT : copy of cdc_lib.v in which every bundle wire gets its own delay of 0 to 4.9 ns before the receiver.
Real wires differ in length. A correct protocol does not care. Used only by tb_cdc."""
import re, sys
s = open(sys.argv[1]).read(); m = re.search(r"ddata <= (\w+); end", s); src = m.group(1)
s = s.replace(m.group(0), "ddata <= skewed; end")
s = s.replace("  assign sready = (req == ack_s);", f"  assign sready = (req == ack_s);\n  reg [W-1:0] skewed; genvar k; generate for (k = 0; k < W; k = k + 1) begin : g_skew\n    initial skewed[k] = 0; always @({src}[k]) skewed[k] <= #(($urandom % 4900) / 1000.0) {src}[k]; end endgenerate")
open(sys.argv[2], "w").write("`timescale 1ns/1ps\n" + s)
