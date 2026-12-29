SHELL=/bin/bash
.SHELLFLAGS=-eu -o pipefail -c
.DELETE_ON_ERROR:
generate: ; mkdir -p $(B) reports; python3 scripts/generate.py
firmware: generate
	$(X)gcc $(CF) -T fw/rom.ld -Wl,-Map=$(B)/rom.map -o $(B)/rom.elf fw/rom_start.S fw/rom.c
	$(X)objcopy -O binary $(B)/rom.elf $(B)/rom.bin; python3 scripts/fwtool.py rom $(B)/rom.bin rtl/gen/boot_rom.v $(B)/rom.hex
	$(X)gcc $(CF) -T fw/app.ld -Wl,-Map=$(B)/app.map -o $(B)/app.elf fw/app_start.S fw/app.c -lgcc
	$(X)objcopy -O binary $(B)/app.elf $(B)/app.bin; $(X)size $(B)/rom.elf $(B)/app.elf
	$(X)gcc $(CF) -T fw/app.ld -o $(B)/app_regs.elf fw/app_start.S fw/app_regs.c -lgcc
	$(X)objcopy -O binary $(B)/app_regs.elf $(B)/app_regs.bin
	$(X)gcc $(CF) -T fw/app.ld -o $(B)/app_bench.elf fw/app_start.S fw/app_bench.c -lgcc
	$(X)objcopy -O binary $(B)/app_bench.elf $(B)/app_bench.bin

R=rtl/*.v rtl/gen/*.v
GF180?=ext/OpenROAD-flow-scripts/flow/platforms/gf180
export GF180
# ---- open checks. Every target fails if its check fails or its tool is missing.
doctor: ; bash scripts/doctor.sh
lint: ; verilator --lint-only -Wall -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-SYNCASYNCNET --top soc_top $(R) && iverilog -g2005 -Wall -s soc_top -o /dev/null $(R) && yosys -q -p "read_verilog $(R); hierarchy -check -top soc_top; proc; opt; check -assert" && echo "PASS lint in 3 tools"
$(B)/vl/tb_vl: firmware $(wildcard rtl/*.v tb/*.sv) ; bash scripts/build_vl.sh $(B)/vl $(R)
sim: $(B)/vl/tb_vl ; bash scripts/seeds.sh 1 10 $(B)/vl/tb_vl reports/seeds_smoke.log
review: ; for f in tb/review/R*.sv; do iverilog -g2012 -s tb_review -o $(B)/review $$f $(R); vvp -n $(B)/review | tee $(B)/review.res; ! grep -qE 'expected|FATAL' $(B)/review.res; echo "PASS reviewer test $$f"; done; bash tb/review/run_round2.sh . | tee $(B)/round2.res; echo "PASS reviewer tests of round 2"; bash tb/review/run_round3.sh . | tee $(B)/round3.res; echo "PASS tests of round 3"; python3 tb/review/r4_checker.py; python3 tb/review/r5_01_equiv.py > /dev/null; echo "PASS ChatGPT's test R5-01"; python3 tb/review/r5_02_route.py > /dev/null; echo "PASS ChatGPT's test R5-02"; python3 tb/review/r5_route_more.py
blocks: firmware review ; for t in periph jtag tap i2c scan cdc bus reset counters; do iverilog -g2012 -s tb_$$t -o $(B)/$$t tb/tb_$$t.sv tb/models.sv $(R); vvp -n $(B)/$$t +seed=1 | grep -aE "PASS|FAIL|CHECKER" | tee $(B)/$$t.res; grep -q ^PASS $(B)/$$t.res; done
special: $(B)/vl/tb_vl ; bash scripts/special.sh; bash scripts/memmix.sh; python3 scripts/bootfuzz.py 40 | tee reports/bootfuzz.log
isa: ; bash scripts/isa.sh
regression: lint blocks special isa cdc ; bash scripts/seeds.sh 1 100 $(B)/vl/tb_vl reports/seeds_100.log
formal: ; bash scripts/formal.sh
cdc rdc: ; python3 scripts/cdc_check.py | tee reports/cdc.log; grep -q "structure: PASS" reports/cdc.log
mutants: ; python3 scripts/mutants.py
# ---- PORTABILITY STUDY in public GF180MCU. Never evidence for SCL.
synth: ; bash scripts/synth_gf.sh $(B)/gf/soc $(R)
gatesim: ; bash scripts/gates.sh $(B)/gf/soc.v
sta: ; python3 scripts/sta.py $(B)/gf/soc.v 20 ss_125C_4v50
sdc-check: ; python3 scripts/sdc_check.py | tee reports/sdc_check.log
GFP?=20
gf-equiv-attack: ; python3 tb/review/r5_equiv_attack.py $(B)/gf/soc.v $(B)/gf/soc_final.v
gf-drc: ; python3 scripts/stream_gds.py soc 2>/dev/null; python3 scripts/tap_check.py $(B)/gf/soc.gds; bash scripts/signoff_drc.sh soc
gf-equiv: ; bash scripts/equiv_gates.sh $(B)/gf/soc.v $(B)/gf/soc_final.v
gf-layout: ; python3 scripts/layout_gf.py soc 1350 $(GFP)
postroute-sta: ; python3 scripts/postroute_sta.py soc $(GFP)
smoke: doctor generate firmware lint blocks sim ; @echo "PASS smoke"
# ---- sign-off targets. They need licensed SCL data. Missing data = failure, never a silent skip.
equiv dft floorplan place cts route extract power drc lvs antenna: ; @bash scripts/need_scl.sh $@
package-check: ; python3 scripts/package.py check
archives: ; python3 scripts/package.py build
release: smoke cdc ; @bash scripts/need_scl.sh release
clean: ; rm -rf $(B)
.PHONY: gf-equiv-attack gf-drc gf-equiv postroute-sta sdc-check review generate firmware doctor lint sim blocks special isa regression formal cdc rdc mutants synth gatesim sta gf-layout smoke equiv dft floorplan place cts route extract power drc lvs antenna package-check archives release clean
# ---- FPGA ----
FP=$(filter-out rtl/tech_cells.v rtl/tech_sram_2kx32.v rtl/crg_cdc_unit.v rtl/soc_top.v rtl/gen/boot_rom.v,$(wildcard rtl/*.v rtl/gen/*.v)) fpga/tech_cells_fpga.v fpga/mem_fpga.v fpga/crg_fpga.v
fpga-fw: firmware ; $(X)gcc $(CF) -T fw/app.ld -o $(B)/app_fpga.elf fw/app_start.S fw/app_fpga.c -lgcc; $(X)objcopy -O binary $(B)/app_fpga.elf $(B)/app_fpga.bin; python3 scripts/fpga_flash.py $(B)/app_fpga.bin $(B)/fpga_flash.hex; python3 scripts/fpga_crg.py fpga/crg_fpga.v
fpga-sim: fpga-fw ; mkdir -p $(B)/fsim; verilator --binary --timing -j 2 -O3 -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -Wno-MULTIDRIVEN --top-module tb_fpga --Mdir $(B)/fsim -o t tb/tb_fpga.sv fpga/dot180_fpga.v $(FP) > $(B)/fsim.log 2>&1 || { grep -m5 rror $(B)/fsim.log; exit 1; }; $(B)/fsim/t | tee reports/fpga_sim.log; grep -q "^PASS FPGA" reports/fpga_sim.log
# the original full-chip tests on the FPGA cells
fpga-seeds: firmware ; mkdir -p $(B)/ft $(B)/vlf; python3 scripts/fpga_crg.py fpga/crg_fpga.v; sed "s/u_ram\.mem\[11'h400\]\[5\]/u_ram.g_byte[0].mem[11'h400][5]/" tb/tb_soc_top.sv > $(B)/ft/tb_soc_top.sv; verilator --binary --timing -j 2 -O3 -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -Wno-MULTIDRIVEN --top-module tb_soc_top --Mdir $(B)/vlf -o tb_vl tb/models.sv $(B)/ft/tb_soc_top.sv rtl/soc_top.v $(FP) > $(B)/vlf.log 2>&1; bash scripts/seeds.sh 1 20 $(B)/vlf/tb_vl reports/fpga_seeds.log
fpga-artix7: fpga-fw ; bash scripts/fpga_artix7.sh 4 2>&1 | tee reports/fpga_artix7.log; exit $${PIPESTATUS[0]}
fpga-artix7-gates: ; python3 scripts/fpga_artix7_gates.py
.PHONY: fpga-fw fpga-sim fpga-seeds fpga-artix7  fpga-artix7-gates
