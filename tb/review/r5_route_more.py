#!/usr/bin/env python3
"""r5_route_more.py : more cases for the routed-layout verdict (R5-02), with the same kind of fake OpenROAD as ChatGPT's test. Run from the repository root."""
import hashlib, json, os, subprocess, sys, tempfile
from pathlib import Path
src = Path("scripts/layout_gf.py").resolve(); FAKE = '''
from pathlib import Path
import os
odb=None
class Tech: pass
class Design:
    def __init__(self,t): pass
    def getBlock(self): return self
    def getNets(self): return []
    def evalTclString(self,s):
        Path("build/gf/.ok").touch()
        if "set ::__f" in s: Path("build/gf/.val").write_text(os.environ["DRVS"] if "$::drc" in s else os.environ.get("ANT","0") if "$::ant" in s else "0")
'''
h = hashlib.sha256(b"layout").hexdigest(); V = "violation type: Short\n"
# name, native count known to this process, report text or None, evidence file or None, antenna, must finish
CASES = [("clean", "0", "", None, "0", True), ("report has a row, router says 0", "0", V, None, "0", False), ("router says 2, report has 1", "2", V, None, "0", False), ("report file missing", "0", None, None, "0", False),
  ("count unknown, no evidence", "none", "", None, "0", False), ("count unknown, evidence clean", "none", "", dict(native=0, rows=0, layout=h), "0", True), ("evidence says 3, report empty", "none", "", dict(native=3, rows=0, layout=h), "0", False),
  ("evidence without a count", "none", "", dict(native=None, rows=0, layout=h), "0", False), ("evidence of another layout", "none", "", dict(native=0, rows=0, layout="00"), "0", False), ("count is not a number", "ERROR", "", None, "0", False), ("negative count", "-1", "", None, "0", False)]
bad = 0
for name, drv, text, ev, ant, good in CASES:
    with tempfile.TemporaryDirectory() as td:
        p = Path(td); (p / "build/gf").mkdir(parents=True); (p / "scripts").mkdir(); (p / "openroad.py").write_text(FAKE); (p / "scripts/postroute_sta.py").write_text('print("Reached STA")'); (p / "build/gf/soc_route0.odb").write_bytes(b"layout")
        if text is not None: (p / "build/gf/soc_route_drc.rpt").write_text(text)
        if ev: (p / "build/gf/soc_router.json").write_text(json.dumps(ev))
        r = subprocess.run([sys.executable, str(src)], cwd=p, capture_output=True, text=True, env=dict(os.environ, PYTHONPATH=td, DRVS=drv, ANT=ant, LAYOUT_STAGE="3", PYTHONDONTWRITEBYTECODE="1")); ok = r.returncode == 0 and "Reached STA" in r.stdout
        crash = "Traceback" in r.stderr; bad += ok != good or crash; print("OK " if ok == good and not crash else "BUG", name, "->", (r.stderr.strip().splitlines() or r.stdout.strip().splitlines())[-1][:110])
print(f"{'FAIL' if bad else 'PASS'} routing verdict: {len(CASES) - bad} of {len(CASES)} cases judged correctly"); sys.exit(bool(bad))
