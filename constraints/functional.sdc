# functional.sdc : timing promises for normal operation. Default period 20 ns (50 MHz), override with $PERIOD.
# STUDY VALUES: uncertainty, I/O delays, loads and drivers are placeholders until a board, package and kit exist.
if {![info exists PERIOD]} { set PERIOD 20.0 }
proc need {x what} { if {[llength $x] == 0} { puts "SDC ERROR: empty selection for $what"; error "empty $what" } ; return $x }
create_clock -name REF -period $PERIOD [need [get_ports clk_ref] clk_ref]
create_clock -name ALT -period $PERIOD [need [get_ports clk_alt] clk_alt]
create_clock -name AON -period 500.0   [need [get_ports clk_aon] clk_aon]
create_clock -name TCK -period 100.0   [need [get_ports tck] tck]
# The SRAM gets the core clock at its own pins, several ns after the chip pin. Its budgets must refer to THAT clock, in both
# directions. Before review finding R3-06 they referred to the chip pin: reads looked better than they are by the whole
# clock-tree delay, writes looked worse, and layout filled the read paths with useless hold buffers.
# -combinational: only the path clk pin -> gates -> SRAM pin is the clock. Without it the tool also counts the way through the
# enable flip-flop of the clock switch, which no clock edge takes, and is about 1.5 ns wrong.
set ref_group {REF}; set alt_group {ALT}
foreach b {0 1 2 3} { set cp [need [get_ports ram${b}_clk] ram${b}_clk]
  create_generated_clock -name RREF$b -source [get_ports clk_ref] -master_clock [get_clocks REF] -combinational $cp
  create_generated_clock -add -name RALT$b -source [get_ports clk_alt] -master_clock [get_clocks ALT] -combinational $cp
  lappend ref_group RREF$b; lappend alt_group RALT$b }
# After the glitch-free mux only one of REF and ALT is alive. Both propagate, each is timed alone.
set_clock_groups -name async -asynchronous -group $ref_group -group $alt_group -group {AON} -group {TCK}
#   Why this is safe: scripts/cdc_check.py proves every path between these groups is a tech_sync2 or the frozen
#   watchdog bundle. The bundle needs its own limit, because set_clock_groups removes the check: hold -> ddata must
#   settle within one AON period (500 ns). scripts/sdc_check.py measures it with the groups removed.
set_clock_uncertainty -setup 0.50 [all_clocks]
set_clock_uncertainty -hold  0.15 [all_clocks]
set_clock_transition 0.30 [all_clocks]
set_case_analysis 0 [need [get_ports scan_mode] scan_mode]
# slow pins, sampled by synchronisers or launched by divided logic: bounded, not ignored
set in  [need [get_ports {uart_rx spi_miso i2c_scl_i i2c_sda_i gpio_i* test_en}] inputs]
set out [need [get_ports {uart_tx spi_sck spi_cs_n spi_mosi i2c_scl_oe i2c_sda_oe gpio_o* gpio_oe*}] outputs]
set_input_delay  -max [expr 0.30*$PERIOD] -clock REF $in
set_input_delay  -min 1.0 -clock REF $in
# These inputs end only in tech_sync2 (proved by cdc_check.py). A synchroniser needs no hold time at its input, and without this
# line layout adds long delay chains in front of them.
set_false_path -hold -from $in
set_output_delay -max [expr 0.30*$PERIOD] -clock REF $out
set_output_delay -min 0.0 -clock REF $out
set_input_delay  -max 25 -clock TCK -clock_fall [get_ports {tms tdi}]
set_input_delay -min 1 -clock TCK -clock_fall [get_ports {tms tdi}]
set_output_delay -max 25 -clock TCK [get_ports {tdo tdo_oe}]
set_output_delay -min 0 -clock TCK [get_ports {tdo tdo_oe}]
# por_n asserts at any time. Its release is synchronised in each domain, recovery/removal of the resulting resets stays timed.
set_false_path -from [need [get_ports por_n] por_n]
# SRAM is cut out of the open study. Its pins appear as ports with ASSUMED budgets: replace by macro Liberty.
foreach b {0 1 2 3} {
  set rq [need [get_ports ram${b}_q*] sram_q]; set rin [need [get_ports "ram${b}_cen_n ram${b}_wen_n* ram${b}_a* ram${b}_d*"] sram_in]
  foreach c {RREF RALT} {
    set_input_delay  -add_delay -max [expr 0.45*$PERIOD] -clock $c$b $rq; set_input_delay  -add_delay -min 0.5 -clock $c$b $rq
    set_output_delay -add_delay -max [expr 0.10*$PERIOD] -clock $c$b $rin; set_output_delay -add_delay -min -0.3 -clock $c$b $rin } }
set_load 0.05 [all_outputs]
set_input_transition 0.5 [all_inputs -no_clocks]
