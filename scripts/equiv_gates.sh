#!/bin/bash
# equiv_gates.sh SYNTH ROUTED : proves with SAT that layout changed no logic. Both netlists keep the same flip-flop names. The flip-flops are cut:
# every flip-flop input and every chip output must be the same function of flip-flop outputs and chip inputs. NOT a proof against the RTL.
set -eu -o pipefail; A=$1; B=$2; O=build/eq; mkdir -p $O; C=build/gates/cells.v; [ -f $C ] || { echo "run make gatesim first"; exit 1; }
python3 - $A $B $O <<'PY'
import re, sys
P = "gf180mcu_fd_sc_mcu9t5v0__"
def cut(path, out):
    s = open(path).read(); ports = []; body = []; n = 0
    # every flip-flop and clock gate becomes: Q = new input, each input pin = new output
    def f(m):
        nonlocal n
        ty, name, pins = m[1], m[2].strip().lstrip("\\"), dict((a, b.strip()) for a, b in re.findall(r"\.(\w+)\s*\(([^()]*)\)", m[3]))
        if re.match(r"(fill|filltie|endcap|antenna)", ty): return ""
        if not re.match(r"(dff|sdff|icgt|lat)", ty): return m[0]
        n += 1; k = re.sub(r"\W", "_", name); r = ""
        for p, w in pins.items():
            if p in ("VDD", "VSS", "VNW", "VPW"): continue
            if p in ("Q", "QN"): ports.append(f"input cq_{k}_{p}"); r += f" assign {w} = cq_{k}_{p} ;\n" if w else ""
            else: ports.append(f"output cd_{k}_{p}"); r += f" assign cd_{k}_{p} = {w} ;\n"
        return r
    s = re.sub(P + r"(\w+?)_?\d* ((?:\\\S+ )|\w+)\s*\((.*?)\);", f, s, flags=re.S)
    h = re.search(r"module soc_core\s*\((.*?)\);", s, re.S)
    dec = r"(?m)^[ \t]*((?:input|output)\b[^;]*);"; rest = s[h.end():]; base = [" ".join(q.split()) for q in re.findall(dec, rest)]; rest = re.sub(dec, "", rest)      # same order of ports in both files
    rest = re.sub(r"(?m)^[ \t]*wire (?:\[\d+:\d+\] )?(\w+) ?;", lambda m: "" if m[1] in {q.split()[-1] for q in base} else m[0], rest)
    s = s[:h.start()] + "module soc_core (" + ", ".join(sorted([x.strip() for x in h[1].split(",")] + [q.split()[1] for q in ports])) + ");\n" + "".join(f" {q};\n" for q in sorted(ports + base)) + rest
    open(out, "w").write(s); print(path, n, "sequential cells cut,", len(ports), "cut points"); return set(ports)
a = cut(sys.argv[1], sys.argv[3] + "/a.v"); b = cut(sys.argv[2], sys.argv[3] + "/b.v")
if a != b: print("cut points differ:", len(a - b), len(b - a), sorted(a ^ b)[:6]); sys.exit("FAIL flip-flops or their pins differ")
PY
for x in a b; do yosys -q -p "read_verilog $C $O/$x.v; hierarchy -top soc_core; proc; flatten; opt_clean; techmap; aigmap; opt_clean; write_aiger -symbols $O/$x.aig" > $O/$x.log 2>&1 || { tail -4 $O/$x.log; exit 1; }; done
python3 - $O <<'PY'
import sys
# both AIGER files must list the same inputs and outputs in the same order, else the comparison would be meaningless
def syms(f):
    d = open(f, "rb").read(); i = d.rfind(b"\nc\n"); t = d[:i if i > 0 else None].split(b"\n"); return [l for l in t if l[:1] in b"io" and l[1:2].isdigit() and b" " in l]
a, b = syms(sys.argv[1] + "/a.aig"), syms(sys.argv[1] + "/b.aig"); print(len(a), "named inputs and outputs"); sys.exit(0 if a == b and len(a) > 10000 else "FAIL port order differs")
PY
yosys-abc -c "cec -n $O/a.aig $O/b.aig" | tee $O/cec.log | tail -2; grep -q "Networks are equivalent" $O/cec.log && echo "PASS routed gates equal synthesised gates" || { echo "FAIL equivalence"; exit 1; }
