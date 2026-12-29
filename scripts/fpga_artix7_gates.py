#!/usr/bin/env python3
"""fpga_artix7_gates.py : runs the demo program on the Artix-7 netlist (after synthesis, before placement, no delays) instead of the source code.
Uses the cell models that come with Yosys, plus tb/xc7_models.v for the blocks Yosys has only as empty boxes. Needs build/a7/a7.json from fpga_artix7.sh."""
import os, re, subprocess, sys
import yowasp_yosys
O = "build/a7"; s = open(os.path.dirname(yowasp_yosys.__file__) + "/share/xilinx/cells_sim.v").read()
for m in ("RAMB18E1", "RAMB36E1"):
    s, n = re.subn(r"(?ms)^(\(\*[^\n]*\*\)\s*)?module %s\b.*?^endmodule" % m, "", s); assert n == 1, m
open(f"{O}/cells.v", "w").write(s)
subprocess.run(["yowasp-yosys", "-q", "-p", f"read_json {O}/a7.json; write_verilog -noattr {O}/a7.v"], check=True)
v = open(f"{O}/a7.v").read(); v, n = re.subn(r'\("(\d+\.\d+)"\)', r"(\1)", v); assert n == 3, n                  # Yosys writes the clock settings as text; a simulator needs numbers
open(f"{O}/a7.v", "w").write(v)
t = open("tb/tb_fpga.sv").read().replace("module tb_fpga;", "module tb_fpga_gates;")
a = t.index("dot180_fpga dut("); b = t.index(";", a)
t = t[:a] + "artix7_top dut(.clk_50mhz(cr), .btn_n(good), .uart_txd(tx), .uart_rxd(rx), .led(led), .scl(scl), .sda(sda), .tck(1'b0), .tms(1'b1), .tdi(1'b1), .tdo(tdo), .test_en(1'b0))" + t[b:]
a = t.index(" for (i = 0; i < 400"); b = t.index("if (edges < 2)"); t = t[:a] + " " + t[b:]          # the result register of the last memory test has no name in the netlist
t = t.replace('software reset, memory test"', 'software reset. Result of the last memory test: not visible in a netlist, NOT CHECKED"').replace("PASS FPGA top", "PASS Artix-7 netlist")
open(f"{O}/tb_gates.sv", "w").write(t)
r = subprocess.run(f"verilator --binary --timing -j 2 -O3 -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -Wno-MULTIDRIVEN --top-module tb_fpga_gates --Mdir {O}/v -o t {O}/tb_gates.sv {O}/a7.v tb/xc7_models.v {O}/cells.v > {O}/v.log 2>&1", shell=True)
if r.returncode: sys.exit(f"FAIL build, see {O}/v.log")
p = subprocess.run([f"{O}/v/t"], capture_output=True, text=True); open("reports/fpga_artix7_gates.log", "w").write(p.stdout + p.stderr); print(p.stdout[-700:])
sys.exit(0 if p.returncode == 0 and re.search(r"(?m)^PASS Artix-7 netlist", p.stdout) else 1)
