#!/usr/bin/env python3
"""bootfuzz.py [N] : damaged flash images against the real boot ROM on the full chip (Verilator).
A program image is accepted only if this file's own rule set says so. Every case names the image the ROM must choose (A, B or E)."""
import struct, sys, subprocess, random, os, concurrent.futures as F
SIM = "build/vl/tb_vl"; N = int(sys.argv[1]) if len(sys.argv) > 1 else 24; rnd = random.Random(3); os.makedirs("build/fuzz", exist_ok=True)
# tiny program: write 0x600D0000 | letter to SCRATCH0 and stop. Each copy carries its own letter.
def prog(letter, pad): return [0x1000B0B7, 0x600D0137, 0x00010113 | letter << 20, 0x0020A023, 0x0000006F] + [rnd.getrandbits(32) for _ in range(pad)]
def sums(w):
    a, b = 1, 0
    for x in w: a = a + x & 0xffffffff; b = b + a & 0xffffffff
    return a, b
def image(w, magic=0x31544F44, length=None, sa=None, sb=None):
    a, b = sums(w); return list(struct.pack("<4I", magic, len(w) * 4 if length is None else length, a if sa is None else sa, b if sb is None else sb) + struct.pack("<%dI" % len(w), *w))
def flash(a, b):
    m = bytearray(b"\xff" * 0x20000); m[:len(a)] = bytes(a); m[0x10000:0x10000 + len(b)] = bytes(b); return m
gA, gB = prog(0x41, 40), prog(0x42, 40); A, B = image(gA), image(gB); cases = [("both good", A, B, "A")]
def bad(name, a): cases.append((name, a, B, "B"))
bad("magic", image(gA, magic=0x31544F45)); bad("length 0", image(gA, length=0)); bad("length not a multiple of 4", image(gA, length=len(gA) * 4 - 2)); bad("length just too big", image(gA, length=0x7004)); bad("length huge", image(gA, length=0xFFFFFFFC))
bad("length sign bit", image(gA, length=0x80000000 | len(gA) * 4)); bad("one word short", image(gA, length=len(gA) * 4 - 4)); bad("one word long", image(gA, length=len(gA) * 4 + 4)); bad("sum A", image(gA, sa=0)); bad("sum B", image(gA, sb=0)); bad("erased flash", [0xff] * 64); bad("zero flash", [0] * 64)
sw = gA[:]; sw[6], sw[7] = sw[7], sw[6]; bad("two words swapped", A[:16] + image(sw)[16:]); big = prog(0x41, 0x7000 // 4 - 5); cases.append(("largest legal image", image(big), B, "A"))
cases.append(("both bad", [0] * 64, [0xff] * 64, "E")); cases.append(("B header damaged too", image(gA, sa=1), image(gB, length=0x7004), "E"))
for i in range(N):
    x = A[:]; k = rnd.randrange(len(x)); x[k] ^= 1 << rnd.randrange(8); bad(f"random bit, byte {k}", x)
def run(i):
    n, a, b, want = cases[i]; p = f"build/fuzz/{i}.hex"; open(p, "w").write("".join("%02x\n" % v for v in flash(a, b)))
    o = subprocess.run([SIM, f"+seed={i * 4 + 1}", f"+flash={p}", "+expect=none", "+tmo=400"], capture_output=True, text=True); t = o.stdout + o.stderr; os.remove(p)
    got = "A" if "status 600d0041" in t else "B" if "status 600d0042" in t else "E" if "status badb0071" in t else "?"; return n, want, got
with F.ThreadPoolExecutor(2) as ex: res = list(ex.map(run, range(len(cases))))
wrong = [r for r in res if r[1] != r[2]]
for r in wrong: print("FAIL %s: ROM chose %s, must choose %s" % (r[0], r[2], r[1]))
print(("FAIL" if wrong else "PASS") + f" boot images: {len(res) - len(wrong)} of {len(res)} handled correctly"); sys.exit(1 if wrong else 0)
