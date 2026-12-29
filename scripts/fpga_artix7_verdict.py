#!/usr/bin/env python3
"""fpga_artix7_verdict.py PERIOD LOG... : reads nextpnr-xilinx logs. A seed counts only if routing finished, no error was printed and every
path between the two system clocks fits in PERIOD. Those two come from the same source, so paths from one to the other count as well.
The tool has no hold check: this script says so every time. Exit 1 when no seed passes."""
import re, sys
T = float(sys.argv[1]); SYS = ("u.u_core.clk", "u.u_core.clkc"); best = None
for f in sys.argv[2:]:
    s = open(f).read(); n = re.search(r"seed(\d+)\.log$", f).group(1)
    done = "ERROR" not in s and s.rstrip().endswith("ROUTER EXIT 0")          # written by fpga_artix7.sh from the exit code of the router
    mhz = {c: float(v) for c, v in re.findall(r"Max frequency for clock\s+'([^']+)':\s+([\d.]+) MHz", s)}                         # the last report wins: after routing
    cross = {(a, b): float(v) for a, b, v in re.findall(r"Max delay posedge (\S+)\s+-> posedge (\S+)\s*:\s+([\d.]+) ns", s)}
    if not done or len(re.findall(r"Max frequency for clock\s+'u\.u_core\.clkc'", s)) < 2 or any(c not in mhz for c in SYS):
        why = re.search(r"ERROR: (.{0,70})", s); print(f"seed {n}: NOT ROUTED  {why.group(1) if why else 'no final timing report'}"); continue
    ns = max([1000 / mhz[c] for c in SYS] + [v for (a, b), v in cross.items() if a in SYS and b in SYS]); ok = ns <= T
    print(f"seed {n}: {'pass' if ok else 'TOO SLOW'}  longest path {ns:.2f} ns of {T:.2f} ns  ({1000 / ns:.1f} MHz)")
    if ok and (best is None or ns < best[0]): best = (ns, n)
print("hold time: NOT CHECKED by this tool; clock paths through logic and other clocks: not judged here")
if best: print(f"best seed {best[1]}")
sys.exit(0 if best else 1)
