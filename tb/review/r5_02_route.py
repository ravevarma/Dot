# R5-02: the routed-layout verdict must not ignore the router's own violation count. ChatGPT's test from its review of 93e8d05, unchanged. Run from the repository root.
import os,subprocess,sys,tempfile
from pathlib import Path
src=Path("scripts/layout_gf.py").resolve()
with tempfile.TemporaryDirectory() as td:
    p=Path(td)
    (p/'build/gf').mkdir(parents=True)
    (p/'openroad.py').write_text("""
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
        if "set ::drc " in s: print("native DRC",os.environ["DRVS"])
        if "set ::__f" in s:
            Path("build/gf/.val").write_text(os.environ["DRVS"] if "$::drc" in s else "0")
""")
    (p/'scripts').mkdir()
    (p/'scripts/postroute_sta.py').write_text('print("Reached STA")')
    bad=[]
    for count,text in [(0,""),(1,"violation type: short"),(1,"")]:
        (p/'build/gf/soc_route_drc.rpt').write_text(text)
        r=subprocess.run([sys.executable,str(src)],cwd=p,capture_output=True,text=True,
            env=dict(os.environ,PYTHONPATH=td,DRVS=str(count),LAYOUT_STAGE="3"))
        print(count,repr(text),r.returncode,r.stdout[-200:],r.stderr[-120:])
        if (r.returncode==0)!=(count==0): bad.append((count,text))
    assert not bad,bad
