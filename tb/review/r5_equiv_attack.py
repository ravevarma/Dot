#!/usr/bin/env python3
"""r5_equiv_attack.py SYNTH ROUTED : single changes to the REAL routed netlist. Every one must be refused by scripts/equiv_gates.sh (R5-01).
Needs make gatesim and a routed layout. About 45 s per case."""
import re, subprocess, sys, os, random, concurrent.futures as F, tempfile, shutil
A, B = sys.argv[1:3]; s = open(B).read(); rnd = random.Random(5); P = "gf180mcu_fd_sc_mcu9t5v0__"; root = os.getcwd()
cells = lambda ty: list(re.finditer(P + ty + r"_\d+ (\S+)\s+\((.*?)\);", s, re.S)); ff = [m for m in cells("dffrnq") if ".D(" in m[0]]
def edit(m, new): return s[:m.start()] + new + s[m.end():]
def pin(m, p): return re.search(r"\." + p + r"\s*\(((?:[^()]|\([^()]*\))*)\)", m[0])[1].strip()
x, y = rnd.sample(ff, 2); n = rnd.choice(cells("nand2")); i = rnd.choice(cells("icgtp")); q = rnd.choice(ff)
sub = lambda m, p, w: re.sub(r"\." + p + r"\s*\((?:[^()]|\([^()]*\))*\)", lambda _: f".{p}({w} )", m[0], count=1)
CASES = [("unchanged", s, True), ("same wires in parentheses", edit(x, sub(x, "D", "(" + pin(x, "D") + " )")), True),
  ("wrong wire in parentheses", edit(x, sub(x, "D", "(" + pin(y, "D") + " )")), False), ("wrong wire in braces", edit(x, sub(x, "D", "{" + pin(y, "D") + " }")), False), ("D input inverted", edit(x, sub(x, "D", "~" + pin(x, "D"))), False),
  ("clock pin moved to a signal", edit(q, sub(q, "CLK", pin(y, "D"))), False), ("reset tied off", edit(q, sub(q, "RN", "1'b1")), False), ("D pin left open", edit(x, sub(x, "D", "")), False), ("D pin removed", edit(x, re.sub(r"\.D\s*\((?:[^()]|\([^()]*\))*\),?", "", x[0], count=1)), False), ("D undefined", edit(x, sub(x, "D", "1'bx")), False),
  ("flip-flop deleted", edit(x, ""), False), ("reset type changed to set", edit(q, q[0].replace("dffrnq", "dffsnq").replace(".RN(", ".SETN(")), False), ("clock edge changed", edit(q, q[0].replace("dffrnq", "dffnrnq").replace(".CLK(", ".CLKN(")), False),
  ("NAND became NOR", edit(n, n[0].replace("nand2", "nor2")), False), ("clock gate enable tied high", edit(i, sub(i, "E", "1'b1")), False), ("second driver on a wire", s.replace("endmodule", f" assign {pin(x, 'D')} = {pin(y, 'D')} ;\nendmodule"), False), ("unknown cell", edit(n, n[0].replace("nand2", "mystery2")), False)]
def run(k):
    name, text, good = CASES[k]; t = tempfile.mkdtemp()
    try:
        os.makedirs(t + "/build/gates"); shutil.copy("build/gates/cells.v", t + "/build/gates/"); open(t + "/b.v", "w").write(text)
        r = subprocess.run(["bash", root + "/scripts/equiv_gates.sh", os.path.abspath(A), t + "/b.v"], cwd=t, capture_output=True, text=True); o = [l for l in r.stdout.splitlines() if l.strip()]; return name, good, r.returncode == 0, " | ".join(o[-2:])[-150:]
    finally: shutil.rmtree(t)
with F.ThreadPoolExecutor(2) as e: res = list(e.map(run, range(len(CASES))))
for name, good, ok, last in res: print("OK " if ok == good else "BUG", name, "->", last)
bad = sum(good != ok for _, good, ok, _ in res); print(f"{'FAIL' if bad else 'PASS'} equivalence checker: {len(res) - bad} of {len(res)} changes to the real netlist judged correctly"); sys.exit(bool(bad))
