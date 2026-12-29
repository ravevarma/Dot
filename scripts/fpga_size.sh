#!/bin/bash
# fpga_size.sh : what the design needs in three FPGA families. Real synthesis of the complete chip with 32 KiB SRAM, boot ROM and boot flash.
set -eu; Y=${YOSYS:-yowasp-yosys}; O=build/fp; mkdir -p $O; [ -f build/fpga_flash.hex ] || { echo "run make fpga-fw first"; exit 1; }
F=$(ls rtl/*.v rtl/gen/*.v | grep -vE 'tech_cells|tech_sram|crg_cdc|soc_top|gen/boot_rom' | tr '\n' ' ')"fpga/tech_cells_fpga.v fpga/mem_fpga.v fpga/crg_fpga.v fpga/dot180_fpga.v"
$Y -q -p "read_verilog -DFPGA_ECP5 $F fpga/ulx3s_top.v; synth_ecp5 -abc9 -top ulx3s_top; delete t:\$scopeinfo; write_json $O/ulx3s.json; tee -o $O/ecp5.txt stat" > $O/ecp5.log 2>&1 || { tail -3 $O/ecp5.log; exit 1; }
$Y -q -p "read_verilog -DFPGA_XILINX $F; synth_xilinx -family xc7 -flatten -top dot180_fpga; tee -o $O/xc7.txt stat" > $O/xc7.log 2>&1 || { tail -3 $O/xc7.log; exit 1; }
$Y -q -p "read_verilog -DFPGA_GOWIN $F; synth_gowin -top dot180_fpga -family gw2a; delete t:\$scopeinfo; write_json $O/gowin.json; tee -o $O/gowin.txt stat" > $O/gowin.log 2>&1 || { tail -3 $O/gowin.log; exit 1; }
