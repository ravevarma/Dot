#!/usr/bin/env python3
"""mutants.py : quarantined fault campaign. Works on copies in build/fault_lab, never on rtl/.
Rule: the clean design must pass every checker first. A mutant counts as caught only if the INTENDED checker names itself
in the output. Compile errors, crashes and unrelated failures do not count."""
import csv, difflib, glob, hashlib, json, os, re, shutil, subprocess, sys
R = os.getcwd(); L = "build/fault_lab"; V = "verification/fault_lab"; CLEAN = sorted(glob.glob("rtl/*.v") + glob.glob("rtl/gen/*.v"))
M = {
 "F01": ("cdc_lib.v", "ddata <= hold; end", "ddata <= sdata; end", "receiver samples the live bus instead of the frozen copy", [("cdc","CDC_UNSYNC"),("tb_cdc","CHECKER cdc_data")]),
 "F02": ("crg_cdc_unit.v", "tech_ckor2  u_gor (.a(gref), .b(galt), .z(clk_sel));", "assign clk_sel = sel_alt ? clk_alt : clk_ref;", "clock chosen by a plain selector", [("cdc","CLOCK_STRUCTURE"),("tb_cdc","CHECKER clk_pulse")]),
 "F03": ("bus_interconnect.v", "fin = (cause_q != E_NONE); fcause = cause_q;", "fin = (cause_q != E_NONE) && (cause_q != E_MAP); fcause = cause_q;", "no immediate answer for an unmapped address", [("tb_bus","CHECKER unmapped_latency")]),
 "F04": ("bus_interconnect.v", "    hit = {NS{1'b0}};\n", "", "default assignment of the slave select removed", [("cdc","LATCH"),("lint","LATCH"),("tb_bus","CHECKER")]),
 "F05": ("crg_cdc_unit.v", "cdc_reset u_rsys(.clk(clk_free), .arst_n(sys_arst_n), .bypass(scan_mode), .rst_n(rst_n));", "assign rst_n = sys_arst_n;", "system reset released without its clock", [("cdc","RESET_SYNC"),("tb_cdc","CHECKER reset_release")]),
 "F06": ("functional.sdc", "set_load 0.05 [all_outputs]", "set_false_path -from [get_clocks REF] -to [get_clocks REF]\nset_load 0.05 [all_outputs]", "a false path hides the whole system clock domain", [("sta","TIMED_COVERAGE_LOST")]),
}
def sh(c): r = subprocess.run(["bash","-c",c], capture_output=True, text=True, timeout=900); return r.returncode, r.stdout + r.stderr
def check(kind, files, sdc, tag):
    f = " ".join(files); b = f"{L}/{tag}"; os.makedirs(b, exist_ok=True)
    if kind == "cdc": return sh(f"python3 scripts/cdc_check.py {f}")
    if kind == "lint": return sh(f"verilator --lint-only -Wall -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-SYNCASYNCNET --top soc_top {f}")
    if kind == "tb_cdc":
        lib = [x for x in files if x.endswith("cdc_lib.v")][0]; g = f.replace(lib, f"{b}/skewed.v")
        return sh(f"python3 scripts/skew.py {lib} {b}/skewed.v && iverilog -g2012 -s tb_cdc -o {b}/cdc tb/tb_cdc.sv {g} 2>&1 | grep -v sorry; vvp -n {b}/cdc")
    if kind == "tb_bus": return sh(f"iverilog -g2012 -s tb_bus -o {b}/bus tb/tb_bus.sv {f} && vvp -n {b}/bus +seed=1")
    if kind == "sta":
        o = {}
        for n, s in (("golden","constraints/functional.sdc"),("this",sdc)):
            o[n] = json.loads(sh(f"python3 scripts/sta.py build/gf/soc.v 20 ss_125C_4v50 {s}")[1].strip().splitlines()[-1])
        g, t = o["golden"], o["this"]; txt = f"golden: {g['timed_endpoints']} timed paths, {g['unconstrained']} unconstrained | tested: {t['timed_endpoints']} timed, {t['unconstrained']} unconstrained"
        bad = int(t["timed_endpoints"]) < int(g["timed_endpoints"]) or int(t["unconstrained"]) > int(g["unconstrained"])
        return int(bad), txt + ("\nTIMED_COVERAGE_LOST" if bad else "\nPASS same coverage")
def ok(kind, rc, out): return rc == 0 and ("PASS" in out or kind == "lint")
rows = []; shutil.rmtree(L, ignore_errors=True); os.makedirs(L); shutil.rmtree(V, ignore_errors=True); os.makedirs(V)
ctrl = {}
for k in ("cdc","lint","tb_cdc","tb_bus","sta"):
    rc, out = check(k, CLEAN, "constraints/functional.sdc", "clean"); ctrl[k] = ok(k, rc, out); open(f"{V}/control_{k}.log","w").write(out[-6000:]); print("clean control", k, "PASS" if ctrl[k] else "FAIL")
if not all(ctrl.values()): sys.exit("clean control failed: no conclusion about mutants is allowed")
def make(ids, tag):
    d = f"{L}/{tag}/src"; os.makedirs(d); files = [shutil.copy(f, d) for f in CLEAN]; sdc = shutil.copy("constraints/functional.sdc", d)
    for i in ids:
        f, a, b = M[i][:3]; p = f"{d}/{f}"; s = open(p).read(); assert s.count(a) == 1, (i, s.count(a)); open(p,"w").write(s.replace(a, b))
    return files, sdc
for i, (f, a, b, what, dets) in M.items():
    files, sdc = make([i], i); src = ("constraints/" if f.endswith("sdc") else "rtl/") + f; o = f"{V}/{i}"; os.makedirs(o)
    shutil.copy(src, f"{o}/corrected_{f}"); shutil.copy(f"{L}/{i}/src/{f}", f"{o}/faulty_{f}.DO_NOT_FABRICATE"); A, B = open(src).read().splitlines(1), open(f"{L}/{i}/src/{f}").read().splitlines(1)
    open(f"{o}/change.diff","w").write("".join(difflib.unified_diff(A, B, "corrected/"+f, "faulty/"+f))); line = next(n+1 for n,(x,y) in enumerate(zip(A,B)) if x != y); H = hashlib.sha256("".join(B).encode()).hexdigest()
    hit = []
    for k, want in dets:
        rc, out = check(k, files, sdc, i); got = rc != 0 and want in out; msg = next((l for l in out.splitlines() if want in l), "")[:140]; hit.append((k, want, got, msg)); open(f"{o}/{k}.log","w").write(out[-6000:])
        print(i, k, want, "CAUGHT" if got else "missed", "|", msg)
    rows.append([i, what, src, line, H[:16], "; ".join(f"{k}: {'caught' if g else 'MISSED'}" for k,_,g,_ in hit), "DETECTED" if all(g for *_, g, _ in hit) else "PARTLY" if any(g for *_, g, _ in hit) else "ESCAPED"])
    if i == "F03": t = open(f"{o}/tb_bus.log").read(); print("   secondary timeout:", re.findall(r"FAIL hole answered.*", t))
files, sdc = make([k for k in M if k != "F06"], "ALL"); n = {k: check(k, files, sdc, "ALL") for k in ("cdc","tb_cdc","tb_bus")}
rows.append(["ALL", "F01 to F05 together", "-", "-", "-", "; ".join(f"{k}: {'caught' if r[0] else 'MISSED'}" for k, r in n.items()), "DETECTED" if all(r[0] for r in n.values()) else "PARTLY"])
csv.writer(open("reports/mutants.csv","w")).writerows([["id","defect","file","line","sha256_16","detectors","result"]] + rows)
d = sum(r[-1] == "DETECTED" for r in rows[:-1]); print(f"mutants detected by every intended checker: {d} of {len(M)}"); sys.exit(d != len(M))
