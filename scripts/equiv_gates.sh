#!/bin/bash
# equiv_gates.sh SYNTH ROUTED : proves with SAT that layout changed no logic. Both netlists keep the same flip-flop names. The flip-flops are cut:
# every flip-flop input and every chip output must be the same function of flip-flop outputs and chip inputs. NOT a proof against the RTL.
# Yosys reads the netlists and hands over the elaborated connections. No netlist text is matched here. (Review finding R5-01: a text pattern
# lost pins whose expression contained parentheses, on both sides, so different designs were called equal.)
# Rejected, never skipped: unknown cells, missing or unconnected or undefined inputs, state left after the cut, undriven or doubly driven wires.
set -eu -o pipefail; A=$1; B=$2; O=build/eq; mkdir -p $O; rm -f $O/*; C=build/gates/cells.v; [ -f $C ] || { echo "FAIL run make gatesim first"; exit 1; }
yosys -q -p "read_verilog $C; proc; write_json $O/models.json" > $O/models.log 2>&1 || { tail -4 $O/models.log; echo "FAIL cell models"; exit 1; }
for x in a b; do f=$A; [ $x = a ] || f=$B; yosys -q -p "read_verilog $f; hierarchy -top soc_core; proc; write_json $O/$x.json" > $O/$x.read.log 2>&1 || { tail -4 $O/$x.read.log; echo "FAIL cannot read $f"; exit 1; }; done
python3 - $O $A $B <<'PY'
import json, re, sys
P = "gf180mcu_fd_sc_mcu9t5v0__"; O = sys.argv[1]; lib = json.load(open(O + "/models.json"))["modules"]
PHYSICAL = re.compile(P + r"(fill|fillcap|filltie|endcap|antenna)(_\d+)?$"); POWER = {"VDD", "VSS", "VNW", "VPW"}
GATE = {"icgtp": dict(CLK="input", E="input", TE="input", Q="output"), "icgtn": dict(CLKN="input", E="input", TE="input", Q="output")}      # clock gates have no model in the library file
state = re.compile(r"\$(_?(DFF|SDFF|ALDFF|DLATCH|SR|FF)|.*(ff|latch|sr)\b|mem)", re.I)
def model(ty):
    if ty in lib: return {n: p["direction"] for n, p in lib[ty]["ports"].items()}, any(state.match(c["type"]) for c in lib[ty]["cells"].values())
    g = re.match(P + r"(icgt[pn])_\d+$", ty); return (GATE[g[1]], True) if g else (None, None)
def die(*a): print(*a); sys.exit("FAIL netlist rejected")
def cut(x, path):
    mods = json.load(open(f"{O}/{x}.json"))["modules"]; m = mods["soc_core"]; ports = dict(m["ports"]); all_cells = m["cells"]; keep = {}; kinds = {}; pins = 0
    if [n for n, k in mods.items() if n != "soc_core" and n not in lib and not k.get("attributes", {}).get("blackbox")]: die(path, "has more than one module")
    base = {n: (p["direction"], len(p["bits"])) for n, p in ports.items()}
    for name, c in m["cells"].items():
        ty = c["type"]; con = c["connections"]
        if PHYSICAL.match(ty):
            if set(con) - POWER - {"I"}: die(path, name, ty, "physical cell with a signal pin", sorted(con))
            continue
        if ty.startswith("$"): keep[name] = c; continue                            # an expression, checked for state after the cut
        d, seq = model(ty)
        if d is None: die(path, name, "unknown cell", ty)
        if set(con) - set(d) - POWER: die(path, name, ty, "unknown pins", sorted(set(con) - set(d)))
        for p, way in d.items():
            if way == "input" and p not in POWER and (len(con.get(p, [])) != 1 or con[p][0] in ("x", "z")): die(path, name, ty, "input", p, "is open, undefined or has the wrong width:", con.get(p))
        if not seq: keep[name] = c; continue
        kinds[name] = re.sub(r"_\d+$", "", ty)                                      # same function, any drive strength
        for p, way in d.items():
            if p in POWER: continue
            pins += 1; q = f"cut:{name}:{p}"
            if way == "input": ports[q] = {"direction": "output", "bits": con[p]}
            elif con.get(p): ports[q] = {"direction": "input", "bits": con[p]}
            else: ports[q] = {"direction": "input", "bits": [10**9 + pins]}         # unused output: the cut point exists all the same
    m["ports"] = {k: ports[k] for k in sorted(ports)}; m["cells"] = keep; m["netnames"] = {}; m.pop("memories", None)
    want = sum(len([p for p in model(all_cells[n]["type"])[0] if p not in POWER]) for n in kinds)
    if pins != want or len(ports) != len(base) + want: die(path, "cut points", pins, "expected", want)
    json.dump({"creator": "equiv_gates", "modules": {"soc_core": m}}, open(f"{O}/{x}.cut.json", "w")); print(f"{path}: {len(kinds)} sequential cells cut, {pins} cut points, {len(keep)} logic cells"); return base, kinds
a, b = cut("a", sys.argv[2]), cut("b", sys.argv[3])
if a[0] != b[0]: die("chip pins differ", sorted(set(a[0].items()) ^ set(b[0].items()))[:6])
if a[1] != b[1]: die("flip-flops differ", sorted(set(a[1].items()) ^ set(b[1].items()))[:6])
if not a[1]: die("no flip-flops found")
json.dump(len(a[1]), open(O + "/n.json", "w"))
PY
for x in a b; do yosys -q -p "read_verilog $C; read_json $O/$x.cut.json; hierarchy -check -top soc_core; check -assert; proc; flatten; opt_clean; techmap; aigmap; opt_clean; select -assert-none t:* t:\$_AND_ %d t:\$_NOT_ %d; write_aiger -symbols $O/$x.aig" > $O/$x.log 2>&1 || { tail -4 $O/$x.log; echo "FAIL netlist rejected"; exit 1; }; done
python3 - $O <<'PY'
import json, re, sys
# Both files must list the same inputs and outputs in the same order and cover every cut point, else the comparison would be meaningless.
O = sys.argv[1]
def syms(x):
    d = open(f"{O}/{x}.aig", "rb").read(); i = d.rfind(b"\nc\n"); f = re.search(rb"i0 \S+\ni1 \S+\n", d)      # the names start directly behind the binary part
    s = [l for l in d[f.start() if f else len(d):i if i > 0 else None].split(b"\n") if re.match(rb"[io]\d+ \S+$", l)]; h = list(map(int, d.split(b"\n")[0].split()[1:6]))
    want = sum(len(p["bits"]) for p in json.load(open(f"{O}/{x}.cut.json"))["modules"]["soc_core"]["ports"].values())
    if h[2] != 0 or h[1] + h[3] != want or len(s) != want: print(x, "header", h, "symbols", len(s), "expected", want); sys.exit("FAIL comparison is incomplete")
    return s
a, b = syms("a"), syms("b"); print(len(a), "named inputs and outputs"); sys.exit(0 if a == b else "FAIL port order differs")
PY
yosys-abc -c "cec -n $O/a.aig $O/b.aig" | tee $O/cec.log | tail -2
if grep -q "Networks are equivalent" $O/cec.log && ! grep -qiE "not equivalent|undecided|error|cannot" $O/cec.log; then echo "PASS routed gates equal synthesised gates"; else echo "FAIL equivalence"; exit 1; fi
