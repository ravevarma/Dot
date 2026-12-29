#!/usr/bin/env python3
"""tap_check.py GDS : latch-up rule DF.13 / DF.14 for 5 V, in the direction that matters: every transistor area must have a tap of its own well
within 15 um. The public deck only asks the opposite question (a tap without a transistor nearby) and so misses transistors far from a tap."""
import sys, klayout.db as k
l = k.Layout(); l.read(sys.argv[1]); t = l.top_cell(); D = l.dbu; R = lambda g: k.Region(t.begin_shapes_rec(l.layer(g, 0))).merged()
comp, nw, np_, pp = R(22), R(21), R(32), R(31); s = round(15 / D); bad = 0
pc, nc = comp & pp, comp & np_
for name, dev, tap in (("PMOS to N-well tap (DF.13)", pc & nw, nc & nw), ("NMOS to substrate tap (DF.14)", nc - nw, pc - nw)):
    far = dev - tap.sized(s); far.merge(); n = far.count(); worst = 0
    if n:
        for q in range(16, 121, 2):
            if (dev - tap.sized(round(q / D))).is_empty(): worst = q; break
    print(f"  {name}: {dev.count()} areas, {tap.count()} taps, {n} areas farther than 15 um" + (f", farthest about {worst or '>120'} um" if n else "")); bad += n
print("FAIL transistors too far from a well tap" if bad else "PASS every transistor has a well tap within 15 um"); sys.exit(bool(bad))
