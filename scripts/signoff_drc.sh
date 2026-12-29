#!/bin/bash
# signoff_drc.sh NAME : the foundry's PUBLIC GF180MCU rule deck (KLayout, 5 metal layers, 9K top) on the full mask geometry. Independent of the router.
# deck: github.com/google/globalfoundries-pdk-libs-gf180mcu_fd_pr, rules/klayout/drc. PDKDRC must point to it.
set -eu; N=$1; D=${PDKDRC:?set PDKDRC to the folder with gf180mcu.drc}; O=$PWD/build/drc; mkdir -p $O; rm -f $O/$N.lyrdb $O/$N.log; rc=0
klayout -b -r $D/gf180mcu.drc -rd input=$PWD/build/gf/$N.gds -rd report=$O/$N.lyrdb -rd thr=2 -rd run_mode=${MODE:-deep} -rd metal_top=9K -rd mim_option=B -rd metal_level=5LM -rd feol=true -rd beol=true -rd offgrid=true -rd conn_drc=false -rd density=false -rd topcell=soc_core > $O/$N.log 2>&1 || rc=$?
python3 - $O/$N.lyrdb $rc <<'PY'
import collections, os, sys, xml.etree.ElementTree as E
f, rc = sys.argv[1], int(sys.argv[2])
if rc or not os.path.exists(f): sys.exit(f"FAIL rule check did not finish, code {rc}")
r = E.parse(f).getroot(); rules = [c.findtext("name") for c in r.iter("category") if c.findtext("name")]; hits = collections.Counter(i.findtext("category").strip("'") for i in r.iter("item"))
for n, k in hits.most_common(): print(f"  {n}: {k}")
if len(rules) < 100: sys.exit(f"FAIL only {len(rules)} rules in the report")
print(f"{'FAIL' if hits else 'PASS'} foundry rule deck: {len(rules)} rules, {sum(hits.values())} violations"); sys.exit(bool(hits))
PY
