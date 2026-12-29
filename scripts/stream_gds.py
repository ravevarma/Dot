#!/usr/bin/env python3
"""stream_gds.py [NAME] : full mask geometry of the routed PUBLIC GF180 study: our wires plus the real cell shapes of the library. NOT for tape-out."""
import glob, os, re, sys, klayout.db as k
N = sys.argv[1] if len(sys.argv) > 1 else "soc"; B = "build/gf"; G = os.environ.get("GF180", "ext/OpenROAD-flow-scripts/flow/platforms/gf180")
t = k.Technology(); t.load(f"{G}/KLayout/gf180mcu_5LM_1TM_9K_9t.lyt"); o = t.load_layout_options; c = o.lefdef_config
c.lef_files = [os.path.abspath(f"{G}/lef/gf180mcu_5LM_1TM_9K_9t_tech.lef"), os.path.abspath(f"{G}/lef/gf180mcu_5LM_1TM_9K_9t_sc.lef")]; c.read_lef_with_def = False
# our own layer table: technology layer name and purpose -> mask layer number
mask = dict(Metal1=34, Via1=35, Metal2=36, Via2=38, Metal3=42, Via3=40, Metal4=46, Via4=41, Metal5=81); lm = k.LayerMap()
for i, (n, g) in enumerate(mask.items()):
    for u in ("", ".PIN", ".FILL"): lm.map(f"{n}{u} : {g}/0", i)
c.layer_map = lm; c.create_other_layers = False; o.lefdef_config = c
m = k.Layout(); m.read(f"{B}/{N}_final.def", o); top = m.cell("soc_core")
for x in m.each_cell():
    if x.cell_index() != top.cell_index() and not x.name.startswith("VIA_"): x.clear()
names = {x.name for x in m.each_cell() if x.name.startswith("gf180mcu_fd_sc")}
for n in sorted(names): m.read(f"{G}/gds/9t/{n}.gds")
out = k.Layout(); out.dbu = m.dbu; r = out.create_cell("soc_core"); r.copy_tree(m.cell("soc_core")); empty = [x.name for x in out.each_cell() if x.is_empty()]
out.write(f"{B}/{N}.gds"); L = {f"{i.layer}/{i.datatype}": k.Region(r.begin_shapes_rec(l)).count() for l, i in ((l, out.get_info(l)) for l in out.layer_indexes())}
print(f"{B}/{N}.gds: {len(names)} cell types, empty cells {empty}, shapes per layer {L}"); sys.exit(1 if empty or any(L.get(f"{g}/0", 0) < 100 for n, g in mask.items() if n != "Metal5") else 0)
