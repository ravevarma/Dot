#!/bin/bash
# fpga_artix7.sh [SEEDS] : complete Artix-7 build with free tools only, no Vivado. Yosys -> nextpnr-xilinx (openXC7) -> prjxray -> .bit file.
# XC7 = folder with nextpnr-xilinx, prjxray, the chip file xc7a35tftg256.bin and a Python environment v (docs/FPGA.md says how to make it).
# nextpnr-xilinx must carry fpga/nextpnr_xilinx_timing.patch, otherwise it leaves the memories out of the timing check. The script tests for that.
set -eu; X=${XC7:-/home/claude/openxc7}; N=$X/nextpnr-xilinx; DB=$N/xilinx/external/prjxray-db/artix7; PART=xc7a35tftg256-1; O=build/a7; mkdir -p $O; Y=${YOSYS:-yowasp-yosys}
XDC=${XDC:-fpga/artix7_timing_study.xdc}
[ -f build/fpga_flash.hex ] || { echo "run make fpga-fw first"; exit 1; }
grep -q dot_bram_clock $N/xilinx/arch.cc || { echo "FAIL nextpnr-xilinx has no memory timing: apply fpga/nextpnr_xilinx_timing.patch and build again"; exit 1; }
F=$(ls rtl/*.v rtl/gen/*.v | grep -vE 'tech_cells|tech_sram|crg_cdc|soc_top|gen/boot_rom' | tr '\n' ' ')"fpga/tech_cells_fpga.v fpga/mem_fpga.v fpga/crg_fpga.v fpga/dot180_fpga.v fpga/artix7_top.v"
rm -f $O/*.fasm $O/*.bit $O/seed*.log
$Y -q -p "read_verilog -DFPGA_XILINX $F; synth_xilinx -family xc7 -flatten -abc9 -top artix7_top; delete t:\$scopeinfo; write_json $O/a7.json; tee -o $O/stat.txt stat" > $O/syn.log 2>&1 || { tail -3 $O/syn.log; exit 1; }
for s in $(seq 1 ${1:-4}); do $N/build/nextpnr-xilinx --chipdb $X/xc7a35tftg256.bin --xdc $XDC --json $O/a7.json --freq 50 --seed $s --timing-allow-fail --fasm $O/seed$s.fasm > $O/seed$s.log 2>&1 && r=0 || r=$?; echo "ROUTER EXIT $r" >> $O/seed$s.log; done
B=$(python3 scripts/fpga_artix7_verdict.py 20.0 $O/seed*.log | tee /dev/stderr | sed -n 's/^best seed //p'); [ -n "$B" ] || exit 1
PYTHONPATH=$X/prjxray:$X/prjxray/third_party/fasm $X/v/bin/python -W ignore $X/prjxray/utils/fasm2frames.py --db-root $DB --part $PART $O/seed$B.fasm $O/dot180.frames 2> $O/frames.log
$X/prjxray/build/tools/xc7frames2bit --part_file $DB/$PART/part.yaml --part_name $PART --frm_file $O/dot180.frames --output_file $O/dot180.bit
echo "bit file: $(stat -c %s $O/dot180.bit) bytes, seed $B, pins from $XDC"
[ "$XDC" != fpga/artix7_timing_study.xdc ] || echo "PLACEHOLDER PINS: this file proves the flow only. Do NOT load it into a board."
