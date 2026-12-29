#!/bin/bash
# signoff_drc.sh NAME : the foundry's PUBLIC GF180MCU rule deck (KLayout, 5 metal layers, 9K top) on the full mask geometry. Independent of the router.
# deck: github.com/google/globalfoundries-pdk-libs-gf180mcu_fd_pr, rules/klayout/drc. PDKDRC must point to it.
set -eu; N=$1; D=${PDKDRC:?set PDKDRC to the folder with gf180mcu.drc}; O=$PWD/build/drc; mkdir -p $O; rm -f $O/$N.lyrdb $O/$N.log; rc=0
# Sections about special devices (eFuse, 10 V LDMOS, YMTP memory, SRAM bit cells) merge whole layers for hours even if no such device exists.
# Each is skipped only if its marker layers hold NO shape at all, and the log says so. Every other line of the deck is unchanged.
python3 - $D/gf180mcu.drc $O/deck.drc <<'PY'
import re, sys
t = open(sys.argv[1]).read(); H = r"#=+\n#-+ *%s *-+\n#=+\n"; n = 0
for name, layers in {"EFUSE": "plfuse efuse_mk", "10V LDNMOS": "mvsd mvpsd ldmos_xtor", "10V LDPMOS": "mvsd mvpsd ldmos_xtor", "YMTP_MK": "ymtp_mk", "5V SRAM": "sramcore", "3.3V SRAM": "sramcore"}.items():
    a = re.search(H % re.escape(name), t); b = re.search(H % r"[^\n]*?", t[a.end():]); body = t[a.end():a.end() + b.start()]
    t = t[:a.end()] + "if " + " && ".join(f"{l}.is_empty?" for l in layers.split()) + f"\nlogger.info(\"SKIPPED section {name}, no shapes on {layers}\")\nelse\n" + body + f"\nend # {name}\n" + t[a.end() + b.start():]; n += 1
open(sys.argv[2], "w").write(t); print(n, "device sections made conditional")
PY
klayout -b -r $O/deck.drc -rd input=$PWD/build/gf/$N.gds -rd report=$O/$N.lyrdb -rd thr=2 -rd run_mode=${MODE:-deep} -rd metal_top=9K -rd mim_option=B -rd metal_level=5LM -rd feol=true -rd beol=true -rd offgrid=true -rd conn_drc=false -rd density=false -rd topcell=soc_core > $O/$N.log 2>&1 || rc=$?
python3 - $O/$N.lyrdb $rc <<'PY'
import collections, os, sys, xml.etree.ElementTree as E
f, rc = sys.argv[1], int(sys.argv[2])
if rc or not os.path.exists(f): sys.exit(f"FAIL rule check did not finish, code {rc}")
r = E.parse(f).getroot(); rules = [c.findtext("name") for c in r.iter("category") if c.findtext("name")]; hits = collections.Counter(i.findtext("category").strip("'") for i in r.iter("item"))
for n, k in hits.most_common(): print(f"  {n}: {k}")
if len(rules) < 100: sys.exit(f"FAIL only {len(rules)} rules in the report")
skip = [l.split("SKIPPED")[1].strip() for l in open(f.replace(".lyrdb", ".log")) if "SKIPPED" in l]; print("  skipped:", "; ".join(skip) or "nothing")
print(f"{'FAIL' if hits else 'PASS'} foundry rule deck: {len(rules)} rules, {sum(hits.values())} violations"); sys.exit(bool(hits))
PY
