#!/usr/bin/env python3
"""r4_checker.py [path/to/postroute_sta.py] [--reproduce] : does the timing verdict fail whenever it must? Run from the repository root.
The first seven cases are ChatGPT's test from its review of PR #8 (findings R4-01 to R4-03): same injected text, same exit codes, same
expected answers. The checker now demands a complete report, so each case starts from a complete clean one, as the review asked.
A fake "openroad" module prints the report. No chip is simulated.  --reproduce: on 82f36fa exactly aborted, port and hold must be wrong."""
import os, subprocess, sys, tempfile
from pathlib import Path
args = [a for a in sys.argv[1:] if a != "--reproduce"]; tool = args[0] if args else "scripts/postroute_sta.py"
CLEAN = dict(setup_wns="2.5e-10", setup_tns="0.0", hold_wns="1.4e-10", hold_tns="0.0", setup_ends="0", hold_ends="0", slew="0", cap="0", fanout="0", pulse="0", pulse_seen="1", unwired="0", partial="0", route_native="0", route_rows="0", antenna="0", open_nets="0", same_layout="1", endpoints="3756")
def report(text="", mx="0.25", mn="0.14", drop=(), end="@@COMPLETE\n", twice="", **new):
    v = {**CLEAN, **new}; return f"worst slack max {mx}\nworst slack min {mn}\n{text}\n" + "".join(f"@@CHECK {k} {x}\n" for k, x in v.items() if k not in drop) + twice + end
chatgpt = [("clean", report(), 0, True), ("setup", report(mx="-3.75", setup_wns="-3.75e-9", setup_tns="-6e-7", setup_ends="435"), 0, False), ("aborted", report(), 9, False),
  ("port", report("a 0.10 0.50 -0.40 (VIOLATED)"), 0, False), ("cell", report("_27494_/A2 7.20 7.61 -0.41 (VIOLATED)"), 0, False), ("rounded", report("_27494_/A2 7.20 7.20 -0.00 (VIOLATED)"), 0, False),
  ("hold", report("tns min -0.07", mn="-0.00", hold_wns="-4e-12", hold_tns="-7e-11", hold_ends="20"), 0, False)]
more = [("stopped half way, exit 0", report(end="", drop=("cap", "fanout")), 0, False), ("no end marker", report(end=""), 0, False), ("text after the end", report(end="@@COMPLETE\nmore\n"), 0, False), ("empty output", "", 0, False), ("killed by signal", report(), -9, False),
  ("old style text only", "worst slack max 0.25\nworst slack min 0.14\n", 0, False), ("tool error text", report("STAERR read_spef : cannot open"), 0, False), ("value twice", report(twice="@@CHECK slew 0\n"), 0, False), ("not a number", report(setup_wns="nan"), 0, False),
  ("no paths at all", report(setup_wns="1e+30"), 0, False), ("tool pointer instead of a count", report(pulse="_706bf61c_p_Seq"), 0, False), ("0.4 ps of missed setup", report(mx="-0.00", setup_wns="-4e-13"), 0, False), ("exactly zero slack", report(mx="0.00", setup_wns="0.0"), 0, True)]
more += [(f"{k} missing", report(drop=(k,)), 0, False) for k in CLEAN] + [(f"{k} = 1", report(**{k: "1"}), 0, False) for k in ("slew", "cap", "fanout", "pulse", "unwired", "partial", "route_native", "route_rows", "antenna", "open_nets", "setup_ends", "hold_ends")] + [("pulse check never ran", report(pulse_seen="0"), 0, False), ("files of another layout", report(same_layout="0"), 0, False), ("almost empty design", report(endpoints="3"), 0, False)]
wrong = []; old = "--reproduce" in sys.argv
with tempfile.TemporaryDirectory() as tmp:
    for name, text, code, good in chatgpt + ([] if old else more):
        Path(tmp, "openroad.py").write_text(f"import os,sys\nsys.stdout.write({text!r}); sys.stdout.flush()\n" + ("os.kill(os.getpid(), 9)\n" if code == -9 else f"raise SystemExit({code})\n"))
        r = subprocess.run([sys.executable, tool], capture_output=True, text=True, env=dict(os.environ, PYTHONPATH=tmp, PYTHONDONTWRITEBYTECODE="1")); ok = (r.returncode == 0) == good and "Traceback" not in r.stderr
        if not ok: wrong.append(name)
        print("OK " if ok else "BUG", name, "->", (r.stdout.splitlines() or ["no output"])[-1][:110])
if old: sys.exit(0 if wrong == ["aborted", "port", "hold"] else 1)
print(f"{'FAIL' if wrong else 'PASS'} timing verdict: {len(chatgpt) + len(more) - len(wrong)} of {len(chatgpt) + len(more)} cases judged correctly"); sys.exit(bool(wrong))
