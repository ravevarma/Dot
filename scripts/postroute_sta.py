#!/usr/bin/env python3
"""postroute_sta.py [NAME PERIOD] : timing of the routed public GF180 layout with extracted wires, both corners, from the saved database. NOT SCL.
The answer is PASS only if every item of CHECKS arrived exactly once, in full precision, and is inside its limit. Anything else is FAIL:
a crashed tool, a missing, doubled or unreadable value, an error text, a missed limit however small (review findings R4-01 to R4-03).
The human-readable report is printed too, but the decision never reads it, except that any VIOLATED line must agree with the counts."""
import hashlib, json, math, os, re, subprocess, sys
# name: (Tcl expression, test, what it is). Slacks are in seconds as the tool stores them, not rounded text.
CHECKS = {
    "setup_wns":   ("[sta::worst_slack_cmd max]",                         lambda v: v >= 0, "worst setup slack"),
    "setup_tns":   ("[sta::total_negative_slack_cmd max]",                lambda v: v == 0, "sum of missed setup"),
    "hold_wns":    ("[sta::worst_slack_cmd min]",                         lambda v: v >= 0, "worst hold slack"),
    "hold_tns":    ("[sta::total_negative_slack_cmd min]",                lambda v: v == 0, "sum of missed hold"),
    "setup_ends":  ("[sta::endpoint_violation_count max]",                lambda v: v == 0, "endpoints that miss setup"),
    "hold_ends":   ("[sta::endpoint_violation_count min]",                lambda v: v == 0, "endpoints that miss hold"),
    "slew":        ("[sta::max_slew_violation_count]",                    lambda v: v == 0, "pins over the slew limit"),
    "cap":         ("[sta::max_capacitance_violation_count]",             lambda v: v == 0, "pins over the capacitance limit"),
    "fanout":      ("[sta::max_fanout_violation_count]",                  lambda v: v == 0, "pins over the fanout limit"),
    "pulse":       ("[regexp -all VIOLATED $::pul]",                      lambda v: v == 0, "clock pulses that are too short"),
    "pulse_seen":  ("[regexp -all {MET|VIOLATED} $::puw]",                lambda v: v >= 1, "clock pulse check that must exist"),
    "unwired":     ("$::unwired",                                           lambda v: v == 0, "loaded drivers without extracted wires"),
    "partial":     ("[regexp -inline {[0-9]+(?= partially)} $::una]",      lambda v: v == 0, "drivers whose wires do not reach every load"),
    "route_native": (None,                                                lambda v: v == 0, "routing violations counted by the router itself"),
    "route_rows":  (None,                                                 lambda v: v == 0, "routing violations in the router's report"),
    "antenna":     (None,                                                 lambda v: v == 0, "antenna violations"),
    "open_nets":   (None,                                                 lambda v: v == 0, "nets without a wire"),
    "same_layout": (None,                                                 lambda v: v == 1, "layout and wire files are the ones the routing evidence was taken from"),
    "endpoints":   ("[llength [all_registers -data_pins]]",               lambda v: v > 1000, "register data pins in the design"),
}
def decide(text, code):
    """returns (list of reasons to fail, values). An empty list means PASS."""
    bad = [] if code == 0 else [f"timing process ended with code {code}"]; val = {}
    for n in CHECKS:
        f = re.findall(rf"(?m)^@@CHECK {n} (.*)$", text)
        if len(f) != 1: bad.append(f"{n}: {len(f)} values instead of 1"); continue
        try: v = float(f[0])
        except ValueError: bad.append(f"{n}: unreadable value '{f[0]}'"); continue
        if not math.isfinite(v) or abs(v) > 1e20: bad.append(f"{n}: no real value ({f[0]})"); continue
        val[n] = v
        if not CHECKS[n][1](v): bad.append(f"{n} = {v:g}: {CHECKS[n][2]}")
    if len(re.findall(r"(?m)^@@COMPLETE$", text)) != 1 or not text.rstrip().endswith("@@COMPLETE"): bad.append("report is not complete")
    for w in sorted(set(re.findall(r"STAERR.*|Error:.*|\[ERROR.*|Traceback.*", text)))[:5]: bad.append("tool error: " + w)
    n = len(re.findall(r"\(VIOLATED\)", text))
    if n: bad.append(f"{n} VIOLATED lines in the report")
    return bad, val
if __name__ == "__main__" and os.environ.get("PR_CHILD") != "1":
    r = subprocess.run([sys.executable, *sys.argv], env={**os.environ, "PR_CHILD": "1"}, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True); print(r.stdout)
    bad, v = decide(r.stdout, r.returncode); g = lambda n, f="{:+.3f} ns", k=1e9: f.format(v[n] * k) if n in v else "?"
    for b in bad: print("  reason:", b)
    c = lambda n: str(int(v[n])) if n in v else "?"
    print(f"{'FAIL' if bad else 'PASS'} routed layout with extracted wires: setup {g('setup_wns')}, hold {g('hold_wns')}, slew {c('slew')}, capacitance {c('cap')}, fanout {c('fanout')}, pulse {c('pulse')} violations"); sys.exit(bool(bad))
if __name__ == "__main__":
    import openroad
    G = os.environ.get("GF180", "ext/OpenROAD-flow-scripts/flow/platforms/gf180"); N, PER = (sys.argv[1:] + ["soc", "20"][len(sys.argv)-1:])[:2]; B = "build/gf"
    tech = openroad.Tech(); d = openroad.Design(tech)          # keep "tech" alive
    def go(c): d.evalTclString("if {[catch {%s} m]} {puts \"STAERR %s : $m\"}; flush stdout" % (c, c.split()[0].strip("{}")))
    for c in ("define_corners ss ff", f"read_liberty -corner ss {B}/ss_125C_4v50.lib", f"read_liberty -corner ff {B}/ff_n40C_5v50.lib", f"read_db {B}/{N}_final.odb", f"set ::PERIOD {PER}", "source constraints/functional.sdc", "set_propagated_clock [all_clocks]",
              f"read_spef -corner ss {B}/{N}_wst.spef", f"read_spef -corner ff {B}/{N}_bst.spef",
              "with_output_to_variable ::una {report_parasitic_annotation -report_unannotated}", f"set f [open {B}/unannotated.txt w]; puts $f $::una; close $f",
              "with_output_to_variable ::pul {report_check_types -min_pulse_width -violators}", "with_output_to_variable ::puw {report_check_types -min_pulse_width}",
              "report_worst_slack -max -digits 4", "report_tns -max -digits 4", "report_worst_slack -min -digits 4", "report_tns -min -digits 4", "report_check_types -max_slew -max_cap -max_fanout -min_pulse_width -violators -digits 4",
              "report_checks -path_delay max -format full_clock_expanded -digits 4", "report_checks -path_delay min -format full_clock_expanded -digits 4", "report_checks -path_delay max -through [get_ports ram*_q*] -format end", "report_checks -path_delay min -to [get_ports {ram*_d* ram*_a* ram*_cen_n ram*_wen_n*}] -format end", "report_power -corner ss", "report_design_area"): go(c)
    # A driver without extracted wires is accepted only if nothing is connected to it (the dummy clock loads, unused outputs).
    block = d.getBlock(); una = open(f"{B}/unannotated.txt").read(); pins = re.findall(r"(?m)^\s*(\S+)/([A-Z]+[0-9]*)\s*$", una); told = re.search(r"Found (\d+) unannotated", una); loaded = 0
    for i, q in pins:
        net = block.findInst(i).findITerm(q).getNet()
        if net and len(net.getITerms()) + len(net.getBTerms()) > 1: loaded += 1; print(f"no extracted wires: {i}/{q}")
    if told and int(told[1]) == len(pins): go(f"set ::unwired {loaded}")          # else the value stays missing and the run fails
    # written by layout_gf.py in the run that routed. Without it these values stay missing and the run fails. (R5-02)
    if os.path.exists(f"{B}/{N}_layout.json"):
        ev = json.load(open(f"{B}/{N}_layout.json")); used = {f"{B}/{N}{x}" for x in ("_final.odb", "_wst.spef", "_bst.spef")}
        for n in ("route_native", "route_rows", "antenna", "open_nets"): print(f"@@CHECK {n} {ev[n]}")
        print("@@CHECK same_layout", int(set(ev["files"]) == used and all(hashlib.sha256(open(f, "rb").read()).hexdigest() == h for f, h in ev["files"].items())), flush=True)
    else: print("no routing evidence for this layout", flush=True)
    for n, (e, _, _) in CHECKS.items(): e and go("puts \"@@CHECK %s %s\"" % (n, e))
    print("@@COMPLETE", flush=True)
