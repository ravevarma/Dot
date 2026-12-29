#!/usr/bin/env python3
"""sta.py NETLIST PERIOD CORNER [SDC] [SPEF|none] : static timing with OpenSTA inside OpenROAD. Prints raw numbers and one JSON line."""
import os, sys, json, re, subprocess
if len(sys.argv) > 6: pass
G = os.environ.get("GF180", "ext/OpenROAD-flow-scripts/flow/platforms/gf180")
net, per, cor = sys.argv[1:4]; sdc = sys.argv[4] if len(sys.argv) > 4 else "constraints/functional.sdc"
if os.environ.get("STA_CHILD") != "1":
    r = subprocess.run([sys.executable, *sys.argv], env={**os.environ, "STA_CHILD": "1"}, capture_output=True, text=True); t = r.stdout + r.stderr
    g = lambda p: (re.findall(p, t) or [None])[-1]
    out = dict(period=float(per), corner=cor, wns_setup=g(r"worst slack max (-?[\d.]+)"), tns_setup=g(r"tns max (-?[\d.]+)"), wns_hold=g(r"worst slack min (-?[\d.]+)"),
      endpoints=g(r"NEND (\d+)"), timed_endpoints=g(r"NTIMED (\d+)"), pulse=g(r"PULSE_VIOL (\d+)"), slew_cap_viol=g(r"SLEWCAP (\d+)"), unconstrained=g(r"There are (\d+) unconstrained"), missing_in=g(r"There are (\d+) input ports missing"), missing_out=g(r"There are (\d+) output ports missing"), error=g(r"(?m)^(ERROR.*|SDC ERROR.*|STAERR.*)$"))
    open(sys.argv[1].rsplit(".",1)[0] + f".{cor}.{per}.sta.txt", "w").write(t); print(json.dumps(out)); sys.exit(0 if r.returncode == 0 and "@@COMPLETE" in t and None not in (out["wns_setup"], out["wns_hold"], out["slew_cap_viol"]) and not out["error"] else 1)   # numbers only: this tool measures, it does not judge
import openroad
tech = openroad.Tech(); d = openroad.Design(tech); T = d.evalTclString
def go(c): T("if {[catch {%s} m]} {puts \"STAERR $m\"}; flush stdout" % c)
go(f"read_lef {G}/lef/gf180mcu_5LM_1TM_9K_9t_tech.lef"); go(f"read_lef {G}/lef/gf180mcu_5LM_1TM_9K_9t_sc.lef"); go(f"read_liberty build/gf/{cor}.lib"); go(f"read_verilog {net}"); go("link_design soc_core")
go(f"set ::PERIOD {per}"); go(f"source {sdc}")
go("check_setup -verbose"); go('report_worst_slack -max'); go('report_tns -max'); go('report_worst_slack -min')
go('set all [all_registers -data_pins]; puts "NEND [llength $all]"; set n 0; foreach pe [find_timing_paths -path_delay max -group_count 100000 -endpoint_count 1] { if {[get_property $pe slack] < 1e20} {incr n} }; puts "NTIMED $n"')
go("report_checks -path_delay max -format full_clock"); go("report_checks -path_delay min"); go("report_check_types -min_pulse_width -violators")
go('puts "SLEWCAP [expr [sta::max_slew_violation_count] + [sta::max_capacitance_violation_count]]"'); go("report_power")
print("@@COMPLETE", flush=True)
