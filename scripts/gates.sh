#!/bin/bash
# gates.sh NETLIST : boots the firmware on the mapped gates (function only, no delays) through the chip pins.
set -eu; N=$1; L=build/gf/tt_025C_5v00.lib; O=build/gates; mkdir -p $O; P=gf180mcu_fd_sc_mcu9t5v0__
yosys -q -p "read_liberty -ignore_miss_func -ignore_miss_dir -ignore_miss_data_latch $L; delete ${P}icgt*; proc; opt_clean; write_verilog -noattr $O/cells.v" > $O/cells.log 2>&1
python3 - $N $O <<'PY'
import re, sys
n = open(sys.argv[1]).read(); O = sys.argv[2]; P = "gf180mcu_fd_sc_mcu9t5v0__"; used = set(re.findall(P + r"\w+", n)); c = open(O + "/cells.v").read(); have = set(re.findall(r"module (\w+)", c))
ex = "".join(f"module {u}(input CLK, input E, input TE, output Q); reg l; always @* if (!CLK) l = E | TE; assign Q = CLK & l; endmodule\n" for u in used if "icgtp" in u)
ex += "".join(f"module {u}(); endmodule\n" for u in used - have if "icgt" not in u); print("cells without logic function:", sorted(u for u in used - have if "icgt" not in u))
n = re.sub(r"\bmodule soc_core\b", "module soc_core_net", n); open(O + "/net.v", "w").write(n); open(O + "/extra.v", "w").write(ex)
PY
S="clk_ref clk_alt clk_aon por_n test_en scan_mode tck tms tdi uart_rx spi_miso i2c_scl_i i2c_sda_i"; T="tdo tdo_oe uart_tx spi_sck spi_cs_n spi_mosi i2c_scl_oe i2c_sda_oe"
{ echo "module soc_core($(for i in $S; do printf 'input wire %s, ' $i; done) $(for i in $T; do printf 'output wire %s, ' $i; done) input wire [7:0] gpio_i, output wire [7:0] gpio_o, output wire [7:0] gpio_oe);"
  echo " wire [31:0] q0,q1,q2,q3,d0,d1,d2,d3; wire [10:0] a0,a1,a2,a3; wire [3:0] w0,w1,w2,w3; wire c0,c1,c2,c3,k0,k1,k2,k3;"
  echo " soc_core_net n($(for i in $S $T gpio_i gpio_o gpio_oe; do printf '.%s(%s), ' $i $i; done) $(for b in 0 1 2 3; do printf '.ram%d_clk(k%d), .ram%d_cen_n(c%d), .ram%d_wen_n(w%d), .ram%d_a(a%d), .ram%d_d(d%d), .ram%d_q(q%d)' $b $b $b $b $b $b $b $b $b $b $b $b; [ $b = 3 ] || printf ', '; done));"
  for b in 0 1 2 3; do echo " tech_sram_2kx32 r$b(.clk(k$b), .cen_n(c$b), .wen_n(w$b), .a(a$b), .d(d$b), .q(q$b));"; done; echo endmodule; } > $O/wrap.v
verilator --binary --timing -j 2 -O3 -CFLAGS -O1 -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -Wno-MULTIDRIVEN --top-module tb_gate --Mdir $O/obj -o tb_gate tb/models.sv tb/tb_gate.sv rtl/soc_top.v rtl/tech_sram_2kx32.v $O/wrap.v $O/net.v $O/extra.v $O/cells.v > $O/build.log 2>&1 || { grep -m5 rror $O/build.log; exit 1; }
python3 scripts/fwtool.py flash build/app.bin $O/f.hex 7; timeout 1500 $O/obj/tb_gate +flash=$O/f.hex 2>&1 | grep -aE "PASS|FAIL|CHECK"
