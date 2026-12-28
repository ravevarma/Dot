#!/usr/bin/env python3
"""package.py build|check : three archives with SHA-256 manifests. Refuses to put fault-lab material into the RTL archive."""
import glob, hashlib, os, re, sys, zipfile
O = "release"; top = lambda *p: sorted(f for q in p for f in glob.glob(q, recursive=True) if os.path.isfile(f) and "__pycache__" not in f)
BAD = re.compile(r"DO_NOT_FABRICATE|fault_lab|faulty")
RTL = top("Makefile","README.md","RESUME.md","LICENCES.md","rtl/**","csr/*","fw/*","tb/**","formal/*","constraints/*","scripts/*","make/*","docs/*")
RTL = [f for f in RTL if f not in ("scripts/mutants.py","scripts/proposal.js")]
SETS = {"DOT-180-v2-RTL.zip": RTL, "DOT-180-Verification.zip": top("reports/*","verification/**","scripts/mutants.py","docs/03*","docs/bug_triage.csv","docs/GATES.md"),
        "DOT-180-Proposal.zip": top("proposal/*","docs/block_diagram.svg","docs/DECISIONS.md","docs/04*","docs/GATES.md","docs/FOUNDRY_BLOCKERS.md","docs/BRINGUP.md")}
sha = lambda b: hashlib.sha256(b).hexdigest()
if sys.argv[1] == "build":
    for f in RTL: assert not BAD.search(f) and not (f.startswith(("rtl/","constraints/")) and re.search(r"assign rst_n = sys_arst_n;|clk_sel = sel_alt \?|set_false_path -from \[get_clocks", open(f, errors="replace").read())) , ("fault material in release", f)
    os.makedirs(O, exist_ok=True)
    for n, files in SETS.items():
        r = n[:-4]
        with zipfile.ZipFile(f"{O}/{n}", "w", zipfile.ZIP_DEFLATED) as z:
            m = []
            for f in files: b = open(f,"rb").read(); z.writestr(f"{r}/{f}", b); m.append(f"{sha(b)}  {f}")
            if "Verif" in n: z.writestr(f"{r}/DO-NOT-FABRICATE.txt", "This archive contains deliberately broken design files. Never pass it to a foundry.\n")
            z.writestr(f"{r}/SHA256SUMS", "\n".join(m) + "\n")
        print(n, len(files), "files", sha(open(f"{O}/{n}","rb").read()))
for n in SETS:
    z = zipfile.ZipFile(f"{O}/{n}"); r = n[:-4]; m = dict(reversed(l.split("  ",1)) for l in z.read(f"{r}/SHA256SUMS").decode().splitlines())
    assert all(sha(z.read(f"{r}/{f}")) == h for f, h in m.items()); assert "RTL" not in n or not any(BAD.search(f) for f in m)
print("PASS package check")
