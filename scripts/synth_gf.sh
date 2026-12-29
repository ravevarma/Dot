#!/bin/bash
# synth_gf.sh OUTPREFIX RTL... : maps the logic to PUBLIC GF180MCU cells. A portability study, NOT SCL.
set -eu; O=$1; shift; L=build/gf/ss_125C_4v50.lib; P=gf180mcu_fd_sc_mcu9t5v0__
F=$(echo "$@" | tr ' ' '\n' | grep -v -e tech_cells.v -e soc_top.v)
[ -f $L ] || { mkdir -p build/gf; for c in ss_125C_4v50 tt_025C_5v00 ff_n40C_5v50 ss_125C_3v00; do gunzip -c ${GF180:?set GF180 to flow/platforms/gf180}/lib/${P}$c.lib.gz > build/gf/$c.lib; done; }
cat > build/tech_gf.v <<EOV
module tech_icg(input clk, input en, input te, output gclk); ${P}icgtp_4 u_icg(.CLK(clk), .E(en), .TE(te), .Q(gclk)); endmodule
module tech_ckand2(input a, input b, output z); ${P}and2_4 u_ck(.A1(a), .A2(b), .Z(z)); endmodule
module tech_ckor2(input a, input b, output z); ${P}or2_4 u_ck(.A1(a), .A2(b), .Z(z)); endmodule
module tech_ckmux2(input a, input b, input s, output z); ${P}mux2_4 u_ck(.I0(a), .I1(b), .S(s), .Z(z)); endmodule
module tech_sync2(input clk, input rst_n, input d, output q); wire m; ${P}dffrnq_1 u_s0(.CLK(clk), .RN(rst_n), .D(d), .Q(m)); ${P}dffrnq_2 u_s1(.CLK(clk), .RN(rst_n), .D(m), .Q(q)); endmodule
(* blackbox *) module tech_sram_2kx32(input clk, input cen_n, input [3:0] wen_n, input [10:0] a, input [31:0] d, output [31:0] q); endmodule
EOV
F=$(echo "$F" | grep -v tech_sram)
printf 'set_driving_cell ${P}buf_4\nset_load 0.03 [all_outputs]\n' > build/abc.constr; sed -i "s/\${P}/$P/" build/abc.constr
# Four cell types have metal pins on which the router's landings break the foundry rules CO.6a or V1.3c (R5-05). Logic mapping does not get to see them.
BAN="aoi221_2 aoi211_2 aoi21_4 xor3_2"
python3 - $L build/gf/abc.lib $BAN <<'PY'
import re, sys
s = open(sys.argv[1]).read(); n = 0
for c in sys.argv[3:]:
    m = re.search(r'cell\s*\(\s*"?gf180mcu_fd_sc_mcu9t5v0__%s"?\s*\)\s*\{' % c, s); i, d = m.end(), 1
    while d: d += {"{": 1, "}": -1}.get(s[i], 0); i += 1
    s = s[:m.start()] + s[i:]; n += 1
open(sys.argv[2], "w").write(s)
PY
cat > $O.ys <<EOY
read_liberty -lib $L
read_verilog $(echo $F | tr '\n' ' ') build/tech_gf.v
hierarchy -check -top soc_core
synth -flatten -top soc_core -run begin:fine
opt_clean
tee -o $O.latch.txt select -list t:\$*latch*
expose -evert t:tech_sram_2kx32
cd soc_core
$(for b in 0 1 2 3; do for q in clk cen_n wen_n a d q; do echo "rename \\u_sram.g_bank[$b].u_ram.$q ram${b}_$q"; done; done)
cd ..
synth -top soc_core -run fine:check
dfflibmap -liberty $L
abc -liberty build/gf/abc.lib -D 14000 -constr build/abc.constr -script scripts/speed.abc
setundef -zero
hilomap -hicell ${P}tieh Z -locell ${P}tiel ZN
clean
rename -hide */w:u_sram.g_bank*
splitnets
opt_clean -purge
check -assert
tee -o $O.stat.txt stat -liberty $L
write_verilog -noattr -noexpr -nohex -nodec $O.v
EOY
sed -i '/^rename -hide/d' $O.ys; yosys -q $O.ys > $O.log 2>&1 || { tail -5 $O.log; exit 1; }
if grep -qE '\$_|\$dff|\$dlatch' $O.v; then echo "FAIL unmapped cells"; exit 1; fi
for c in $BAN; do ! grep -q "${P}$c " $O.v || { echo "FAIL $c is still used"; exit 1; }; done
grep -E "Number of cells|Chip area" $O.stat.txt | tail -2; echo "flip-flops: $(grep -oE 's?dff[a-z]*q_[124] +[0-9]+' $O.stat.txt | awk '{s+=$2} END{print s}')  latch cells: $(grep -oE '__lat[a-z]*_[0-9] +[0-9]+' $O.stat.txt | awk '{s+=$2} END{print s+0}')"
