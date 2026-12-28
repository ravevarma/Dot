#!/usr/bin/env python3
"""sdc_check.py [SDC] [NETLIST] : does the constraint file time what the silicon will do? Needs a synthesised netlist (make synth).
1 SRAM data must be launched and captured by the clock that ARRIVES AT THE SRAM, not by the clock at the chip pin (review finding R3-06).
2 The watchdog bundle, whose paths the clock groups cut, must settle within one clk_aon period: measured here with the groups removed.
Exit 1 if a point fails. The delays are those of the unbuffered netlist, so only the comparison counts here, not the numbers."""
import os, re, subprocess, sys
S = sys.argv[1] if len(sys.argv) > 1 else "constraints/functional.sdc"; N = sys.argv[2] if len(sys.argv) > 2 else "build/gf/soc.v"
if os.environ.get("SDC_CHILD"):
    import openroad
    G = os.environ.get("GF180", "ext/OpenROAD-flow-scripts/flow/platforms/gf180"); t = openroad.Tech(); T = openroad.Design(t).evalTclString
    def go(c): T("if {[catch {%s} m]} {puts \"STAERR $m\"}; flush stdout" % c)
    for c in (f"read_lef {G}/lef/gf180mcu_5LM_1TM_9K_9t_tech.lef", f"read_lef {G}/lef/gf180mcu_5LM_1TM_9K_9t_sc.lef", "read_liberty build/gf/ss_125C_4v50.lib", f"read_verilog {N}", "link_design soc_core", "set ::PERIOD 20", f"source {os.environ['SDC_FILE']}", "set_propagated_clock [all_clocks]"): go(c)
    for b in range(4) if os.environ["SDC_CHILD"] == "ram" else ():
        print(f"@@ram{b}", flush=True); go(f"report_checks -path_delay max -from [get_ports ram{b}_q*] -format full"); print(f"@@wr{b}", flush=True); go(f"report_checks -path_delay max -to [get_ports ram{b}_d*] -format full"); print(f"@@clk{b}", flush=True); go(f"report_checks -path_delay max -to [get_ports ram{b}_d*] -format full_clock")
    if os.environ["SDC_CHILD"] == "ram": print("@@end", flush=True); sys.exit()
    print("@@bundle", flush=True)
    go("set f {}; foreach n [get_nets u_crg.u_cmd.hold*] { foreach p [get_pins -of_objects $n] { if {[get_property $p direction] == \"output\"} { lappend f [get_cells -of_objects $p] } } }; puts \"HOLD [llength $f]\"")
    go("report_checks -path_delay max -from $f -to [get_clocks AON] -format full")
    print("@@end", flush=True); sys.exit()
open("build/gf/nogroup.sdc", "w").write("".join(l for l in open(S) if not l.startswith("set_clock_groups"))); out = ""
for mode, f in (("ram", S), ("bundle", "build/gf/nogroup.sdc")):
    r = subprocess.run([sys.executable, __file__, S, N], env={**os.environ, "SDC_CHILD": mode, "SDC_FILE": f}, capture_output=True, text=True); o = r.stdout + r.stderr; out += o
    if "STAERR" in o or "@@end" not in o: print(o[-1500:]); sys.exit("FAIL sdc_check could not run")
sec = dict(re.findall(r"@@(\w+)\n(.*?)(?=@@)", out, re.S)); bad = 0
for b in range(4):
    arr = [float(x) for x in re.findall(r"([\d.]+) \^ u_crg\.u_icore\.u_icg/Q", sec[f"clk{b}"])]      # the core clock gate drives the SRAM clock pins directly
    if not arr: print(sec[f"clk{b}"]); sys.exit("FAIL no clock arrival")
    net = lambda k: [float(x) for x in re.findall(r"^\s+(-?[\d.]+)\s+-?[\d.]+\s+clock network delay", sec[k], re.M)]
    lat, cap = net(f"ram{b}")[0], net(f"wr{b}")[-1]
    ok = arr[0] - 0.05 <= lat <= 1.05 * arr[0] and 0.95 * arr[0] <= cap <= arr[0] + 0.05; bad |= not ok    # a small error is allowed only on the safe side
    print(f"{'ok  ' if ok else 'BAD '} SRAM bank {b}: clock arrives after {arr[0]:.2f} ns, constraints assume {lat:.2f} for reads and {cap:.2f} for writes")
x = sec["bundle"]; cnt = re.search(r"HOLD (\d+)", x); launch = re.search(r"([\d.]+)\s+([\d.]+) \^ \S+/CLK", x); end = re.search(r"([\d.]+)\s+data arrival time", x)
if not (cnt and int(cnt[1]) == 17 and launch and end): print(x); sys.exit("FAIL bundle not found")
dly = float(end[1]) - float(launch[2]); bk = dly < 500; print(f"{'ok  ' if bk else 'BAD '} watchdog bundle: {cnt[1]} wires, slowest needs {dly:.1f} ns, allowed 500 ns (one clk_aon period)"); bad |= not bk
print("FAIL: R3-06 SRAM pins are timed against the wrong clock point" if bad else "PASS SRAM pins are timed at the SRAM"); sys.exit(bad)
