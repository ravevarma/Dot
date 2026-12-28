# functional.sdc : timing promises for normal operation. Default period 20 ns (50 MHz), override with $PERIOD.
# STUDY VALUES: uncertainty, I/O delays, loads and drivers are placeholders until a board, package and kit exist.
if {![info exists PERIOD]} { set PERIOD 20.0 }
proc need {x what} { if {[llength $x] == 0} { puts "SDC ERROR: empty selection for $what"; error "empty $what" } ; return $x }
create_clock -name REF -period $PERIOD [need [get_ports clk_ref] clk_ref]
create_clock -name ALT -period $PERIOD [need [get_ports clk_alt] clk_alt]
create_clock -name AON -period 500.0   [need [get_ports clk_aon] clk_aon]
create_clock -name TCK -period 100.0   [need [get_ports tck] tck]
# After the glitch-free mux only one of REF and ALT is alive. Both propagate, each is timed alone.
set_clock_groups -name async -asynchronous -group {REF} -group {ALT} -group {AON} -group {TCK}
#   Why this is safe: scripts/cdc_check.py proves every path between these groups is a tech_sync2 or the frozen
#   watchdog bundle. The bundle needs its own limit, because set_clock_groups removes the check: hold -> ddata must
#   settle within one AON period (500 ns). Post-route: verify with set_max_delay -ignore_clock_latency in a separate run.
set_clock_uncertainty -setup 0.50 [all_clocks]
set_clock_uncertainty -hold  0.15 [all_clocks]
set_clock_transition 0.30 [all_clocks]
set_case_analysis 0 [need [get_ports scan_mode] scan_mode]
# slow pins, sampled by synchronisers or launched by divided logic: bounded, not ignored
set in  [need [get_ports {uart_rx spi_miso i2c_scl_i i2c_sda_i gpio_i* test_en}] inputs]
set out [need [get_ports {uart_tx spi_sck spi_cs_n spi_mosi i2c_scl_oe i2c_sda_oe gpio_o* gpio_oe*}] outputs]
set_input_delay  -max [expr 0.30*$PERIOD] -clock REF $in
set_input_delay  -min 1.0 -clock REF $in
set_output_delay -max [expr 0.30*$PERIOD] -clock REF $out
set_output_delay -min 0.0 -clock REF $out
set_input_delay  -max 25 -clock TCK -clock_fall [get_ports {tms tdi}]
set_input_delay -min 1 -clock TCK -clock_fall [get_ports {tms tdi}]
set_output_delay -max 25 -clock TCK [get_ports {tdo tdo_oe}]
set_output_delay -min 0 -clock TCK [get_ports {tdo tdo_oe}]
# por_n asserts at any time. Its release is synchronised in each domain, recovery/removal of the resulting resets stays timed.
set_false_path -from [need [get_ports por_n] por_n]
# SRAM is cut out of the open study. Its pins appear as ports with ASSUMED budgets: replace by macro Liberty.
set_input_delay  -max [expr 0.45*$PERIOD] -clock REF [need [get_ports {ram0_q* ram1_q* ram2_q* ram3_q*}] sram_q]
set_input_delay  -min 0.5 -clock REF [get_ports {ram0_q* ram1_q* ram2_q* ram3_q*}]
set rin [need [get_ports {ram0_cen_n ram1_cen_n ram2_cen_n ram3_cen_n ram0_wen_n* ram1_wen_n* ram2_wen_n* ram3_wen_n* ram0_a* ram1_a* ram2_a* ram3_a* ram0_d* ram1_d* ram2_d* ram3_d*}] sram_in]
set_output_delay -max [expr 0.10*$PERIOD] -clock REF $rin
set_output_delay -min -0.3 -clock REF $rin
set_load 0.05 [all_outputs]
set_input_transition 0.5 [all_inputs -no_clocks]
