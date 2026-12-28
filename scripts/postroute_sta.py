#!/usr/bin/env python3
"""postroute_sta.py [NAME PERIOD] : timing of the routed public GF180 layout with extracted wires, both corners, from the saved database. NOT SCL."""
import os, re, subprocess, sys
if os.environ.get("PR_CHILD") != "1":          # the parent reads the numbers and decides: a missed limit is a failed run
    r = subprocess.run([sys.executable, *sys.argv], env={**os.environ, "PR_CHILD": "1"}, capture_output=True, text=True); t = r.stdout + r.stderr; print(t)
    g = lambda x: float((re.findall(x, t) or ["nan"])[0]); su, ho, sl = g(r"worst slack max (-?[\d.]+)"), g(r"worst slack min (-?[\d.]+)"), len(re.findall(r"\S+/\S+ .*-\d.\d+ \(VIOLATED\)", t))
    ok = su >= 0 and ho >= 0 and sl == 0 and "STAERR" not in t
    print(f"{'PASS' if ok else 'FAIL'} routed layout with extracted wires: setup {su:+.2f} ns, hold {ho:+.2f} ns, {sl} slew or capacitance violations"); sys.exit(not ok)
import openroad
G = os.environ.get("GF180", "ext/OpenROAD-flow-scripts/flow/platforms/gf180"); N, PER = (sys.argv[1:] + ["soc", "20"][len(sys.argv)-1:])[:2]; B = "build/gf"
tech = openroad.Tech(); d = openroad.Design(tech)          # keep "tech" alive
for c in ("define_corners ss ff", f"read_liberty -corner ss {B}/ss_125C_4v50.lib", f"read_liberty -corner ff {B}/ff_n40C_5v50.lib", f"read_db {B}/{N}_final.odb", f"set ::PERIOD {PER}", "source constraints/functional.sdc", "set_propagated_clock [all_clocks]",
          f"read_spef -corner ss {B}/{N}_wst.spef", f"read_spef -corner ff {B}/{N}_bst.spef", "report_worst_slack -max", "report_tns -max", "report_worst_slack -min", "report_tns -min", "report_check_types -max_slew -max_cap -min_pulse_width -violators",
          "report_checks -path_delay max -format full_clock_expanded", "report_checks -path_delay min -format full_clock_expanded", "report_checks -path_delay max -through [get_ports ram*_q*] -format end", "report_checks -path_delay min -to [get_ports {ram*_d* ram*_a* ram*_cen_n ram*_wen_n*}] -format end", "report_power -corner ss", "report_design_area"):
    d.evalTclString("if {[catch {%s} m]} {puts \"STAERR %s : $m\"}; flush stdout" % (c, c.split()[0]))
