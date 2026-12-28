#!/usr/bin/env python3
"""cdc_check.py : structural audit of clocks, resets and latches on the elaborated netlist.

Yosys turns the RTL into flip-flops and gates. For every flip-flop this script finds which clock domain
drives it and which flip-flops can reach its data input. A path from another domain is legal only if it is
  (a) one wire, straight from a flip-flop, into the first stage of tech_sync2, or
  (b) a frozen bundle listed in WAIVERS with its reason.
Also: only tech_* cells may touch a clock, every asynchronous reset must come from cdc_reset of the same domain,
and no latch may exist outside tech_icg. It is a structural check. It does not prove protocols (see tb_cdc.sv).
"""
import json, subprocess, sys, re, glob, collections
files = sys.argv[1:] or sorted(glob.glob("rtl/*.v") + glob.glob("rtl/gen/*.v")); files = [f for f in files if not f.endswith("tech_cells.v")]
STUB = """
(* blackbox *) module tech_icg(input clk, input en, input te, output gclk); endmodule
(* blackbox *) module tech_ckand2(input a, input b, output z); endmodule
(* blackbox *) module tech_ckor2(input a, input b, output z); endmodule
(* blackbox *) module tech_ckmux2(input a, input b, input s, output z); endmodule
(* blackbox *) module tech_sync2(input clk, input rst_n, input d, output q); endmodule
"""
open("build/cdc_stub.v","w").write(STUB)
top = "soc_core"
subprocess.run(["yosys","-q","-p",f"read_verilog build/cdc_stub.v {' '.join(files)}; hierarchy -check -top {top}; proc -noopt; opt_clean; memory_dff; memory_collect; flatten; opt_clean; write_json build/cdc.json"], check=True)
m = json.load(open("build/cdc.json"))["modules"][top]; cells = m["cells"]
name = {}
for n, v in m["netnames"].items():
    for i, b in enumerate(v["bits"]):
        if b not in name or len(n) < len(name[b][0]) and not n.startswith("$"): name[b] = (n, i)
nm = lambda b: "const" if isinstance(b, str) else "%s[%d]" % name.get(b, ("?", 0))
drv, seq = {}, {}
MEM = ("$mem","$mem_v2")
for c, v in cells.items():
    t = v["type"]
    for p, bits in v["connections"].items():
        if v["port_directions"][p] == "output":
            for b in bits: drv[b] = (c, p)
errors, info = [], collections.Counter()
def err(k, msg): errors.append((k, msg))
# ---- clock tracing
ROOT = {"clk_ref":"REF","clk_alt":"ALT","clk_aon":"AON","tck":"TCK"}; port = {b: p for p, v in m["ports"].items() for b in v["bits"] if v["direction"] == "input"}
def clock(b, depth=0):
    if b in port: return ROOT.get(port[b], "PIN:" + port[b])
    c, p = drv[b]; v = cells[c]; x = v["connections"]; t = v["type"]
    if t == "tech_icg": return clock(x["clk"][0])
    if t == "tech_ckand2": return clock(x["a"][0])
    if t == "tech_ckor2": return "SYS"
    if t == "tech_ckmux2": return clock(x["a"][0])
    if t == "$not": return clock(x["A"][0])
    err("CLOCK_STRUCTURE", f"clock net {nm(b)} is made by ordinary logic ({t}) in {c}"); return "BAD"
FF = {"$dff","$dffe","$adff","$adffe","$sdff","$sdffe","$sdffce","$aldff","$dffsr"}
ffs, latches = [], []
for c, v in cells.items():
    t, x = v["type"], v["connections"]
    if t in FF: ffs.append((c, x["CLK"][0], x["D"] + x.get("EN", []) + x.get("SRST", []), x["Q"], x.get("ARST", [None])[0]))
    elif t == "tech_sync2": ffs.append((c, x["clk"][0], x["d"], x["q"], x["rst_n"][0]))
    elif "latch" in t: latches.append(c); err("LATCH", f"latch {nm(x['Q'][0])} ({len(x['Q'])} bits)")
    elif t in MEM:
        w = len(x["WR_DATA"]); 
        if x["WR_CLK"] and not isinstance(x["WR_CLK"][0], str): ffs.append((c, x["WR_CLK"][0], x["WR_DATA"]+x["WR_ADDR"]+x["WR_EN"], x["RD_DATA"], None))
dom, qdom = {}, {}
for c, clk, d, q, r in ffs:
    dom[c] = clock(clk)
    for b in q: qdom[b] = c
SCAN = {b for b, p in port.items() if p == "scan_mode"}
def inputs(c):
    # Functional mode: a multiplexer steered directly by the scan_mode pin passes only its "0" side.
    v = cells[c]; x = v["connections"]
    if v["type"] == "$mux" and x["S"][0] in SCAN: info["scan muxes seen in functional mode"] += 1; return list(x["A"])
    return [i for p, bs in x.items() if v["port_directions"][p] == "input" for i in bs]
def fan(bits):
    seen, st, out = set(), [b for b in bits if not isinstance(b, str)], set()
    while st:
        b = st.pop()
        if b in seen: continue
        seen.add(b)
        if b in qdom: out.add(("ff", b)); 
        elif b in port: out.add(("pin", b))
        elif b in drv:
            v = cells[drv[b][0]]
            if v["type"].startswith("tech_"): continue
            st += [i for i in inputs(drv[b][0]) if not isinstance(i, str)]
    return out
WAIVERS = [(r"u_crg\.u_cmd\.hold", r"u_crg\.(u_cmd\.|cmd_q)", "bundle frozen by the req/ack handshake"),]
STATIC = {"scan_mode"}                      # tied off in every functional mode
cross = collections.Counter()
for c, clk, d, q, r in ffs:
    t = cells[c]["type"]; dd = dom[c]
    for k, b in fan(d):
        sd = dom[qdom[b]] if k == "ff" else ("STATIC" if port[b] in STATIC else {"tms":"TCK","tdi":"TCK"}.get(port[b], "PIN"))
        if sd in (dd, "STATIC"): continue
        src, dst = nm(b), nm(q[0])
        if t == "tech_sync2":
            if k == "ff" and d[0] != b or k == "pin" and d[0] != b and cells[drv[d[0]][0]]["type"] not in ("$not","$logic_not"): err("CDC_LOGIC", f"{src} ({sd}) passes through logic before synchroniser {dst} ({dd})")
            cross[(sd, dd)] += 1; info["synchronised"] += 1; continue
        w = [x for x in WAIVERS if re.search(x[0], src) and re.search(x[1], dst)]
        if w: info["waived bundle bits"] += 1; continue
        err("CDC_UNSYNC", f"{src} ({sd}) -> {dst} ({dd}) without a synchroniser")
# several bits of one register through parallel synchronisers = possible incoherent value
par = collections.defaultdict(set)
for c, clk, d, q, r in ffs:
    if cells[c]["type"] == "tech_sync2" and not isinstance(d[0], str) and d[0] in qdom and dom[qdom[d[0]]] != dom[c]: par[(qdom[d[0]], dom[c])].add(d[0])
OKPAR = {"u_crg.cause": "changes only while the reading domain is held in reset"}
for (sc, dd), bs in par.items():
    n = nm(next(iter(bs))).split("[")[0]
    if len(bs) > 1 and n not in OKPAR: err("CDC_MULTIBIT", f"{len(bs)} bits of {n} cross to {dd} through separate synchronisers")
# ---- reset release
def rst_src(b):
    seen, st, out = set(), [b], set()
    while st:
        b = st.pop()
        if b in seen or isinstance(b, str): continue
        seen.add(b)
        if b in port: out.add(port[b]) ; continue
        if b in qdom: out.add(qdom[b]); continue
        if b not in drv: continue
        st += inputs(drv[b][0])
    return out
for c, clk, d, q, r in ffs:
    if r is None or isinstance(r, str): continue
    if re.search(r"u_r(ref|alt|mux|aon|sys|sa)\.s|u_tap\.u_r\.s", nm(q[0])): info["reset synchroniser stages"] += 1; continue
    srcs = rst_src(r); good = [s for s in srcs if s in dom and dom[s] == dom[c] and re.search(r"(u_r(ref|alt|mux|aon|sys|sa)|u_tap\.u_r)\.s", nm(next(b for b in cells[s]["connections"]["Q"])))]
    if not good: err("RESET_SYNC", f"{nm(q[0])} ({dom[c]}) uses a reset that is not released by its own clock")
    else: info["flip-flop groups with synchronised reset"] += 1
res = collections.Counter(e[0] for e in errors)
print("domains:", dict(collections.Counter(dom.values()))); print("info:", dict(info)); print("crossings:", {f"{a}->{b}": n for (a,b), n in cross.items()})
for k, msg in sorted(set(errors))[:40]: print("VIOLATION", k, msg)
if len(ffs) < 100: print("VIOLATION TOOL almost no flip-flops found"); sys.exit(2)
print("CDC/RDC/clock/latch structure:", "PASS" if not errors else "FAIL " + str(dict(res))); sys.exit(1 if errors else 0)
