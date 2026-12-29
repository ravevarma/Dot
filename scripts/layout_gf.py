#!/usr/bin/env python3
"""layout_gf.py [NAME SIDE_UM PERIOD] : place and route soc_core logic in PUBLIC GF180MCU. NOT an SCL layout. SRAM is outside (its pins are on the edge)."""
import hashlib, json, os, re, sys, openroad
from openroad import odb
G = os.environ.get("GF180", "ext/OpenROAD-flow-scripts/flow/platforms/gf180"); N, SIDE, PER = (sys.argv[1:] + ["soc", "1350", "20"][len(sys.argv)-1:])[:3]; SIDE = int(SIDE); B = "build/gf"; C = "gf180mcu_fd_sc_mcu9t5v0__"
tech = openroad.Tech(); d = openroad.Design(tech)
def step(title, tcl):
    print(f"\n######## {title}", flush=True)
    for l in filter(None, map(str.strip, tcl.splitlines())):
        d.evalTclString("set ok %s/.ok; file delete $ok; if {[catch {%s} m]} {puts \"ERROR: $m\"} else {close [open $ok w]}; flush stdout" % (B, l))
        if not os.path.exists(B + "/.ok"): sys.exit("stopped at: " + l)
def tcl(e): d.evalTclString("set ::__f [open %s/.val w]; puts $::__f %s; close $::__f" % (B, e)); return open(B + "/.val").read().strip()
def sha(f): return hashlib.sha256(open(f, "rb").read()).hexdigest()
# Routing evidence. The router knows its violation count only in the process that routed; a saved layout does not contain it, and
# the text report alone can be empty for other reasons. So the native count is written down at once, tied to the layout file by
# checksum, and must agree with the report. (Review finding R5-02: only the text report was read.)
RPT, EVID = f"{B}/{N}_route_drc.rpt", f"{B}/{N}_router.json"
def rows(): return len(re.findall("violation type", open(RPT).read())) if os.path.exists(RPT) else None
def native():
    d.evalTclString("set ::drc none; catch {set ::drc [detailed_route_num_drvs]}"); v = tcl("$::drc"); return int(v) if re.fullmatch(r"\d+", v) else None
def forget():
    for f in (RPT, EVID): os.path.exists(f) and os.remove(f)
STAGE = os.environ.get("LAYOUT_STAGE", "1"); STAGE2 = STAGE != "1"
SOURCE = {"1": "", "2": f"{B}/{N}_tree.odb", "3": f"{B}/{N}_route0.odb"}[STAGE]
# stage 2:      # the clock-tree tool accepts one clock per pin, so the SRAM pin clocks come back in a fresh process
step("load", f"""
set_thread_count 2
define_corners ss ff
"""+("" if STAGE2 else f"""read_lef {G}/lef/gf180mcu_5LM_1TM_9K_9t_tech.lef
read_lef {G}/lef/gf180mcu_5LM_1TM_9K_9t_sc.lef
""")+f"""read_liberty -corner ss {B}/ss_125C_4v50.lib
read_liberty -corner ff {B}/ff_n40C_5v50.lib
"""+(f"read_db {SOURCE}" if STAGE2 else f"""read_verilog {B}/{N}.v
link_design soc_core""")+f"""
set ::PERIOD {PER}
source constraints/functional.sdc
set_dont_use {{{C}*_1 {C}dly* {C}lat* {C}fillcap* {C}aoi221_2 {C}aoi211_2 {C}aoi21_4 {C}xor3_2}}
set_layer_rc -layer Metal2 -resistance 2.25636E-01 -capacitance 1.35357E-04
set_layer_rc -layer Metal3 -resistance 2.25636E-01 -capacitance 1.46141E-04
set_layer_rc -layer Metal4 -resistance 2.25637E-01 -capacitance 1.50688E-04
set_layer_rc -layer Metal5 -resistance 5.85545E-02 -capacitance 1.55595E-04
source scripts/gf_wires.tcl""")
if not STAGE2:
  um = lambda v: round(v * tech.getDB().getTech().getDbUnitsPerMicron()); fp = d.getFloorplan(); E = 12
  fp.initFloorplan(odb.Rect(0,0,um(SIDE),um(SIDE)), odb.Rect(um(E),um(E),um(SIDE-E),um(SIDE-E)), fp.findSite("GF018hv5v_green_sc9"))
  T = tech.getDB().getTech()
  for i in range(1, 6):
      l = T.findLayer(f"Metal{i}"); fp.makeTracks(l, l.getOffsetX(), l.getPitchX(), l.getOffsetY(), l.getPitchY())
  # The foundry rule DF.13/DF.14 allows 15 um from any 5 V transistor to its well tap (R5-04), the usual recipe (100) gives 50. Rows that share a
  # well have their taps 24 um apart, so 12 um sideways is the most. 13 um in one row would leave no gap for the widest clock buffer.
  step("pins, taps, power grid", f"""
place_pins -hor_layers Metal3 -ver_layers Metal4
tapcell -distance 24 -tapcell_master {C}filltie -endcap_master {C}endcap
source {G}/openROAD/pdn/global_connect.tcl
global_connect
source scripts/gf_pdn.tcl
pdngen""")
  step("placement and buffering", f"""
set_routing_layers -signal Metal2-Metal5 -clock Metal3-Metal5
set_global_routing_layer_adjustment Metal2-Metal5 0.25
global_placement -density 0.62 -timing_driven
estimate_parasitics -placement
repair_design -slew_margin 25 -cap_margin 25
repair_tie_fanout {C}tieh/Z
repair_tie_fanout {C}tiel/ZN
detailed_placement""")
  step("clock tree", f"""
repair_clock_inverters
delete_generated_clock [get_clocks {{RREF* RALT*}}]
clock_tree_synthesis -root_buf {C}clkbuf_16 -buf_list {{{C}clkbuf_4 {C}clkbuf_8 {C}clkbuf_16}} -sink_clustering_enable
write_db {B}/{N}_tree.odb""")
  sys.stdout.flush(); os.environ["LAYOUT_STAGE"] = "2"; os.execv(sys.executable, [sys.executable, *sys.argv])
if STAGE == "2":
  step("timing repair with the full constraints", f"""
set_routing_layers -signal Metal2-Metal5 -clock Metal3-Metal5
set_global_routing_layer_adjustment Metal2-Metal5 0.25
set_propagated_clock [all_clocks]
estimate_parasitics -placement
repair_clock_nets
detailed_placement
estimate_parasitics -placement
repair_design -slew_margin 25 -cap_margin 25
repair_timing -setup -setup_margin 0.8 -repair_tns 100
repair_timing -hold -hold_margin 0.20 -setup_margin 0.5
detailed_placement
check_placement -verbose
write_db {B}/{N}_cts.odb
write_def {B}/{N}cts_final.def""")
  step("after clock tree, estimated wires", """
report_worst_slack -max
report_tns -max
report_worst_slack -min
report_check_types -max_slew -max_cap -violators
report_checks -path_delay max -fields {slew cap}
report_design_area""")
  if os.environ.get("STOP_BEFORE_ROUTE"): sys.exit(0)
  forget()
  step("routing", f"""
pin_access
global_route -guide_file {B}/{N}.guide -allow_congestion -congestion_iterations 50
repair_antennas {C}antenna -iterations 5
detailed_route -output_drc {B}/{N}_route_drc.rpt -verbose 1 -droute_end_iter 40
write_db {B}/{N}_route0.odb""")
  json.dump(dict(native=native(), rows=rows(), layout=sha(f"{B}/{N}_route0.odb")), open(EVID, "w"))
  sys.stdout.flush(); os.environ["LAYOUT_STAGE"] = "3"; os.execv(sys.executable, [sys.executable, *sys.argv])
# Repairing antennas after routing adds diodes and REMOVES the wires of those nets. They must be routed again, every time.
# (R4-04: our round 3 layout ended with one net that had no wire at all, while the log still said 0 routing violations.)
carried = None
if os.path.exists(EVID):
    carried = json.load(open(EVID))
    if carried["layout"] != sha(SOURCE): sys.exit("FAIL the routing evidence belongs to another layout")
def open_nets(): return [n.getName() for n in d.getBlock().getNets() if n.getSigType() not in ("POWER", "GROUND") and len(n.getITerms()) + len(n.getBTerms()) > 1 and any(i.isOutputSignal() for i in n.getITerms()) + any(x.getIoType() == "INPUT" for x in n.getBTerms()) and not n.getWire()]
for turn in range(1, 7):
    step(f"antenna repair and rerouting, turn {turn}", f"""
set_routing_layers -signal Metal2-Metal5 -clock Metal3-Metal5
set ::ant [check_antennas]""")
    if tcl("$::ant") == "0" and not open_nets(): break
    forget(); carried = None                                     # whatever was known is no longer true
    step("reroute", f"""
repair_antennas {C}antenna -iterations 1
detailed_route -output_drc {B}/{N}_route_drc.rpt -verbose 1 -droute_end_iter 40""")
os.path.exists(f"{B}/{N}_layout.json") and os.remove(f"{B}/{N}_layout.json")
# Taps that no transistor needs break the foundry's rules DF.13 and DF.14 (3,063 messages in round 5). The filler takes their place.
step("count the well taps", f"""
set ::taps 0
foreach i [[ord::get_db_block] getInsts] {{ if {{[string match "*__filltie" [[$i getMaster] getName]]}} {{ incr ::taps }} }}""")
if tcl("$::taps") != "0":
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import idle_taps
    gone = idle_taps.idle(d.getBlock(), G)
    for i in [x for x in d.getBlock().getInsts() if x.getName() in gone]: odb.dbInst.destroy(i)
else: print("IDLE_TAPS none: the layout has no tap cells", flush=True)
step("finish", f"""
set ::ant [check_antennas]
check_placement -verbose
filler_placement {{{C}fill_64 {C}fill_32 {C}fill_16 {C}fill_8 {C}fill_4 {C}fill_2 {C}fill_1}}
global_connect
write_db {B}/{N}_final.odb
write_def {B}/{N}_final.def
write_verilog {B}/{N}_final.v""")
nat = native()                                                  # known only if this process routed
if nat is None and carried: nat = carried["native"]             # else the number written down by the process that did
drc = rows(); op = open_nets(); an = tcl("$::ant")
print(f"ROUTE_DRC native {nat} report {drc}  ANTENNA {an}  OPEN_NETS {len(op)} {op[:5]}", flush=True)
if nat is None or drc is None: sys.exit("FAIL no complete evidence about the routing rules")
if nat != drc: sys.exit("FAIL the router's own count and its report disagree")
if drc or op or an != "0": sys.exit("FAIL the routed layout has rule, antenna or connection errors")
R = G + "/openROAD/rcx/gf180mcu_1p5m_1tm_9k_sp_smim_OPTB_%s.rules"
step("extraction and post-route timing", f"""
define_process_corner -ext_model_index 0 X
extract_parasitics -ext_model_file {R % 'wst'}
write_spef {B}/{N}_wst.spef
extract_parasitics -ext_model_file {R % 'bst'}
write_spef {B}/{N}_bst.spef
""")
FILES = [f"{B}/{N}{x}" for x in ("_final.odb", "_wst.spef", "_bst.spef")]          # the timing verdict accepts exactly these files and no others
if all(map(os.path.exists, FILES)): json.dump(dict(route_native=nat, route_rows=drc, antenna=int(an), open_nets=len(op), files={f: sha(f) for f in FILES}), open(f"{B}/{N}_layout.json", "w"), indent=1)
print("LAYOUT FLOW FINISHED", flush=True)
# Timing is read in a NEW process. In this one the tool still holds its placement estimates and silently ignores the extracted
# wires (review finding R3-07: that is how our first layout seemed to meet 50 MHz).
os.execv(sys.executable, [sys.executable, "scripts/postroute_sta.py", N, PER])
