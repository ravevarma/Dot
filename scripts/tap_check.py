#!/usr/bin/env python3
"""tap_check.py GDS : latch-up rule DF.13 / DF.14 for 5 V, in the direction that matters: every transistor area must have a tap of its own well
within 15 um. The public deck only asks the opposite question (a tap without a transistor nearby) and so misses transistors far from a tap."""
import sys, klayout.db as k
l = k.Layout(); l.read(sys.argv[1]); t = l.top_cell(); D = l.dbu; R = lambda g: k.Region(t.begin_shapes_rec(l.layer(g, 0))).merged()
comp, nw, np_, pp = R(22), R(21), R(32), R(31); s = round(15 / D); bad = 0
pc, nc = comp & pp, comp & np_
# N-wells are stripes along the cell rows (fillers close every gap). Stripes are handled in four groups that lie far enough apart that a tap
# can never be counted for another stripe.
rows = k.Region(); bb = t.bbox()
for w in nw.each(): rows.insert(k.Box(bb.left, w.bbox().bottom, bb.right, w.bbox().top))
rows = sorted(rows.merged().each(), key=lambda w: w.bbox().bottom); groups = [k.Region([w for i, w in enumerate(rows) if i % 4 == g]) for g in range(4)]
if min(b.bbox().bottom - a.bbox().top for a, b in zip(rows, rows[4:])) < 2 * s: sys.exit("FAIL wells are not arranged as expected")
def covered(tap, wells, um):            # reach of a tap, but only inside its own well
    if wells is None: return tap.sized(round(um / D)).merged()          # the P substrate is one piece
    out = k.Region()
    for g in groups: out += (tap & g).sized(round(um / D)) & g
    return out.merged()
for name, dev, tap, wells in (("PMOS to N-well tap (DF.13)", pc & nw, nc & nw, nw), ("NMOS to substrate tap (DF.14)", nc - nw, pc - nw, None)):
    far = (dev - covered(tap, wells, 15)).merged(); n = far.count(); worst = next((q for q in range(16, 121, 2) if (dev - covered(tap, wells, q)).is_empty()), ">120") if n else 0
    print(f"  {name}: {dev.count()} areas, {tap.count()} taps, {n} areas farther than 15 um" + (f", farthest about {worst} um, e.g. at {[ (round(x.bbox().center().x*D), round(x.bbox().center().y*D)) for x in list(far.each())[:4]]}" if n else "")); bad += n
print("FAIL transistors too far from a well tap" if bad else "PASS every transistor has a well tap within 15 um"); sys.exit(bool(bad))
