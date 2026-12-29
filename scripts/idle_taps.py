"""idle_taps.py : finds well-tap cells that no transistor needs. idle(block, G) returns their names.
Foundry rules DF.13 / DF.14 as coded for 5 V: a tap with no transistor of its well type within 15 um is an error. tapcell places taps on a fixed
grid, so the empty half of the core is full of them. They do nothing there. Row-end cells are treated the same way. An
endcap is a filler with a tap that also stretches the wells 2.5 um past the end of the row; without it the row ends like any other filler, and
the foundry deck (well width, spacing and enclosure) must accept that. A tap is returned as soon as one of the two rules calls it useless.
The opposite and dangerous case, a transistor without a tap, is judged afterwards on the finished mask by scripts/tap_check.py."""
import klayout.db as k
TURN = {"R0": k.Trans.R0, "R180": k.Trans.R180, "MX": k.Trans.M0, "MY": k.Trans.M90}
def idle(block, G, um=15.0):
    per = block.getDbUnitsPerMicron(); shapes = {}; dev = {"p": k.Region(), "n": k.Region()}; taps = []
    def cell(name):
        if name not in shapes:
            l = k.Layout(); l.read(f"{G}/gds/9t/{name}.gds"); c = l.cell(name); assert abs(l.dbu - 0.001) < 1e-9
            R = lambda g: k.Region(c.begin_shapes_rec(l.layer(g, 0))).merged()
            comp, nw, np_, pp = R(22), R(21), R(32), R(31); shapes[name] = dict(p=comp & pp & nw, n=(comp & np_) - nw, ptie=(comp & np_) & nw, ntie=(comp & pp) - nw)
        return shapes[name]
    for i in block.getInsts():
        m = i.getMaster(); s = cell(m.getName()); b = i.getBBox(); nm = lambda v: round(v * 1000 / per); t = k.Trans(TURN[i.getOrient()], 0, 0)
        o = t * k.Box(0, 0, nm(m.getWidth()), nm(m.getHeight())); t = k.Trans(nm(b.xMin()) - o.left, nm(b.yMin()) - o.bottom) * t
        if m.getName().endswith(("__filltie", "__endcap")): taps.append((i.getName(), s["ptie"].transformed(t), s["ntie"].transformed(t)))
        else:
            dev["p"].insert(s["p"].transformed(t)); dev["n"].insert(s["n"].transformed(t))
    d = round(um * 1000); rp, rn = dev["p"].sized(d).merged(), dev["n"].sized(d).merged(); P, Q = k.Region(), k.Region()
    for _, a, b in taps: P.insert(a); Q.insert(b)
    P, Q = P.merged().not_interacting(rp), Q.merged().not_interacting(rn)
    pb, qb = ({(x.bbox().left, x.bbox().bottom) for x in r.each()} for r in (P, Q)); key = lambda r: (r.bbox().left, r.bbox().bottom)
    a = {n for n, p, _ in taps if key(p) in pb}; b = {n for n, _, q in taps if key(q) in qb}
    print(f"IDLE_TAPS all {len(taps)}  no PMOS near {len(a)}  no NMOS near {len(b)}  removed {len(a | b)}", flush=True); return a | b
