#!/usr/bin/env python3
"""preplace_gf.py [NAME SIDE_UM PERIOD] : quick timing after placement and buffering, ideal clocks. First half of the flow for soc_core logic in PUBLIC GF180MCU. NOT an SCL layout. SRAM is outside (its pins are on the edge)."""
import os, re, sys, openroad
from openroad import odb
G = os.environ.get("GF180", "ext/OpenROAD-flow-scripts/flow/platforms/gf180"); N, SIDE, PER = (sys.argv[1:] + ["soc", "1350", "20"][len(sys.argv)-1:])[:3]; SIDE = int(SIDE); B = "build/gf"; C = "gf180mcu_fd_sc_mcu9t5v0__"
tech = openroad.Tech(); d = openroad.Design(tech)
def step(title, tcl):
    print(f"\n######## {title}", flush=True)
    for l in filter(None, map(str.strip, tcl.splitlines())):
        d.evalTclString("set ok %s/.ok; file delete $ok; if {[catch {%s} m]} {puts \"ERROR: $m\"} else {close [open $ok w]}; flush stdout" % (B, l))
        if not os.path.exists(B + "/.ok"): sys.exit("stopped at: " + l)
step("load", f"""
set_thread_count 2
define_corners ss ff
read_lef {G}/lef/gf180mcu_5LM_1TM_9K_9t_tech.lef
read_lef {G}/lef/gf180mcu_5LM_1TM_9K_9t_sc.lef
read_liberty -corner ss {B}/ss_125C_4v50.lib
read_liberty -corner ff {B}/ff_n40C_5v50.lib
read_verilog {B}/{N}.v
link_design soc_core
set ::PERIOD {PER}
source constraints/functional.sdc
set_dont_use {{{C}*_1 {C}dly* {C}lat* {C}fillcap*}}
set_layer_rc -layer Metal2 -resistance 2.25636E-01 -capacitance 1.35357E-04
set_layer_rc -layer Metal3 -resistance 2.25636E-01 -capacitance 1.46141E-04
set_layer_rc -layer Metal4 -resistance 2.25637E-01 -capacitance 1.50688E-04
set_layer_rc -layer Metal5 -resistance 5.85545E-02 -capacitance 1.55595E-04
set_wire_rc -signal -layer Metal3
set_wire_rc -clock -layer Metal4""")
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

step("timing", """
estimate_parasitics -placement
repair_timing -setup
report_worst_slack -max
report_tns -max
report_checks -path_delay max -endpoint_path_count 1 -group_path_count 400 -format end
report_checks -path_delay max -format full -fields {slew cap}
report_checks -path_delay min -format full""")
