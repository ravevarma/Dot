#!/usr/bin/env python3
"""layout_gf.py [NAME SIDE_UM PERIOD] : place and route soc_core logic in PUBLIC GF180MCU. NOT an SCL layout. SRAM is outside (its pins are on the edge)."""
import os, re, sys, openroad
from openroad import odb
G = os.environ.get("GF180", "ext/OpenROAD-flow-scripts/flow/platforms/gf180"); N, SIDE, PER = (sys.argv[1:] + ["soc", "1350", "20"][len(sys.argv)-1:])[:3]; SIDE = int(SIDE); B = "build/gf"; C = "gf180mcu_fd_sc_mcu9t5v0__"
tech = openroad.Tech(); d = openroad.Design(tech)
def step(title, tcl):
    print(f"\n######## {title}", flush=True)
    for l in filter(None, map(str.strip, tcl.splitlines())):
        d.evalTclString("set ok %s/.ok; file delete $ok; if {[catch {%s} m]} {puts \"ERROR: $m\"} else {close [open $ok w]}; flush stdout" % (B, l))
        if not os.path.exists(B + "/.ok"): sys.exit("stopped at: " + l)
STAGE2 = os.environ.get("LAYOUT_STAGE") == "2"      # the clock-tree tool accepts one clock per pin, so the SRAM pin clocks come back in a fresh process
step("load", f"""
set_thread_count 2
define_corners ss ff
"""+("" if STAGE2 else f"""read_lef {G}/lef/gf180mcu_5LM_1TM_9K_9t_tech.lef
read_lef {G}/lef/gf180mcu_5LM_1TM_9K_9t_sc.lef
""")+f"""read_liberty -corner ss {B}/ss_125C_4v50.lib
read_liberty -corner ff {B}/ff_n40C_5v50.lib
"""+(f"read_db {B}/{N}_tree.odb" if STAGE2 else f"""read_verilog {B}/{N}.v
link_design soc_core""")+f"""
set ::PERIOD {PER}
source constraints/functional.sdc
set_dont_use {{{C}*_1 {C}dly* {C}lat* {C}fillcap*}}
set_layer_rc -layer Metal2 -resistance 2.25636E-01 -capacitance 1.35357E-04
set_layer_rc -layer Metal3 -resistance 2.25636E-01 -capacitance 1.46141E-04
set_layer_rc -layer Metal4 -resistance 2.25637E-01 -capacitance 1.50688E-04
set_layer_rc -layer Metal5 -resistance 5.85545E-02 -capacitance 1.55595E-04
set_wire_rc -signal -layer Metal3
set_wire_rc -clock -layer Metal4""")
if not STAGE2:
  um = lambda v: round(v * tech.getDB().getTech().getDbUnitsPerMicron()); fp = d.getFloorplan(); E = 12
  fp.initFloorplan(odb.Rect(0,0,um(SIDE),um(SIDE)), odb.Rect(um(E),um(E),um(SIDE-E),um(SIDE-E)), fp.findSite("GF018hv5v_green_sc9"))
  T = tech.getDB().getTech()
  for i in range(1, 6):
      l = T.findLayer(f"Metal{i}"); fp.makeTracks(l, l.getOffsetX(), l.getPitchX(), l.getOffsetY(), l.getPitchY())
  step("pins, taps, power grid", f"""
place_pins -hor_layers Metal3 -ver_layers Metal4
tapcell -distance 100 -tapcell_master {C}filltie -endcap_master {C}endcap
source {G}/openROAD/pdn/global_connect.tcl
global_connect
source {G}/openROAD/pdn/pdn_grid_strategy_9t_6M.cfg
pdngen""")
  step("placement and buffering", f"""
set_routing_layers -signal Metal2-Metal5 -clock Metal3-Metal5
set_global_routing_layer_adjustment Metal2-Metal5 0.25
global_placement -density 0.62
estimate_parasitics -placement
repair_design -slew_margin 15 -cap_margin 15
repair_tie_fanout {C}tieh/Z
repair_tie_fanout {C}tiel/ZN
detailed_placement""")
  step("clock tree", f"""
repair_clock_inverters
delete_generated_clock [get_clocks {{RREF* RALT*}}]
clock_tree_synthesis -root_buf {C}clkbuf_16 -buf_list {{{C}clkbuf_4 {C}clkbuf_8 {C}clkbuf_16}} -sink_clustering_enable
write_db {B}/{N}_tree.odb""")
  sys.stdout.flush(); os.environ["LAYOUT_STAGE"] = "2"; os.execv(sys.executable, [sys.executable, *sys.argv])
step("timing repair with the full constraints", f"""
set_routing_layers -signal Metal2-Metal5 -clock Metal3-Metal5
set_global_routing_layer_adjustment Metal2-Metal5 0.25
set_propagated_clock [all_clocks]
estimate_parasitics -placement
repair_clock_nets
detailed_placement
estimate_parasitics -placement
repair_timing -setup
repair_timing -hold -hold_margin 0.12
detailed_placement
check_placement -verbose
write_db {B}/{N}_cts.odb""")
step("after clock tree, estimated wires", """
report_worst_slack -max
report_tns -max
report_worst_slack -min
report_design_area""")
step("routing", f"""
pin_access
global_route -guide_file {B}/{N}.guide -allow_congestion -congestion_iterations 50
repair_antennas {C}antenna -iterations 5
detailed_route -output_drc {B}/{N}_route_drc.rpt -verbose 1 -droute_end_iter 40
write_db {B}/{N}_route0.odb
repair_antennas {C}antenna -iterations 5
check_antennas
filler_placement {{{C}fill_64 {C}fill_32 {C}fill_16 {C}fill_8 {C}fill_4 {C}fill_2 {C}fill_1}}
global_connect
puts "ROUTE_DRC [detailed_route_num_drvs]"
write_db {B}/{N}_final.odb
write_def {B}/{N}_final.def
write_verilog {B}/{N}_final.v""")
R = G + "/openROAD/rcx/gf180mcu_1p5m_1tm_9k_sp_smim_OPTB_%s.rules"
step("extraction and post-route timing", f"""
define_process_corner -ext_model_index 0 X
extract_parasitics -ext_model_file {R % 'wst'}
write_spef {B}/{N}_wst.spef
read_spef -corner ss {B}/{N}_wst.spef
extract_parasitics -ext_model_file {R % 'bst'}
write_spef {B}/{N}_bst.spef
read_spef -corner ff {B}/{N}_bst.spef
report_worst_slack -max
report_tns -max
report_worst_slack -min
report_tns -min
report_checks -path_delay max -format full_clock_expanded
report_checks -path_delay min -format full_clock_expanded
report_check_types -max_slew -max_cap -min_pulse_width -violators
report_clock_skew
report_power -corner ss
report_power -corner ff
report_design_area
check_setup -verbose""")
print("LAYOUT FLOW FINISHED")
