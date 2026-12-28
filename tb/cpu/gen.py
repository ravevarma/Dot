"""gen.py SEED : random RV32IM program (600 instructions). Ends by storing registers and memory at 0x80010000."""
import random, sys
r = random.Random(int(sys.argv[1])); R = lambda: r.choice([i for i in range(1, 29)]); L = []
edge = [0, 1, 2, 0x7fffffff, 0x80000000, 0xffffffff, 0xffffff80, 0x7f]
for i in range(1, 29): L.append(f"li x{i}, {r.choice(edge) if r.random() < .4 else r.getrandbits(32)}")
L += ["li x30, 0x80010080", "li x31, 0"]          # x30 data area, x31 loop counter
RR = "add sub sll slt sltu xor srl sra or and mul mulh mulhsu mulhu div divu rem remu".split(); RI = "addi slti sltiu xori ori andi".split()
for n in range(600):
    k = r.random()
    if k < .5: L.append(f"{r.choice(RR)} x{R()}, x{r.randrange(0,29)}, x{r.randrange(0,29)}")
    elif k < .65: L.append(f"{r.choice(RI)} x{R()}, x{r.randrange(0,29)}, {r.randrange(-2048,2048)}")
    elif k < .72: L.append(f"{r.choice(['slli','srli','srai'])} x{R()}, x{R()}, {r.randrange(32)}")
    elif k < .76: L.append(f"{r.choice(['lui','auipc'])} x{R()}, {r.getrandbits(20)}")
    elif k < .84: s, o = r.choice([("sb",1),("sh",2),("sw",4)]); L.append(f"{s} x{R()}, {r.randrange(0,256//o)*o}(x30)")
    elif k < .92: s, o = r.choice([("lb",1),("lbu",1),("lh",2),("lhu",2),("lw",4)]); L.append(f"{s} x{R()}, {r.randrange(0,256//o)*o}(x30)")
    elif k < .98: L.append(f"{r.choice('beq bne blt bge bltu bgeu'.split())} x{R()}, x{R()}, 1f"); L += [f"addi x{R()}, x{R()}, {r.randrange(99)}" for _ in range(r.randrange(1,4))]; L.append("1:")
    else: L.append(f"jal x{R()}, 1f"); L.append("addi x1, x1, 1"); L.append("1:")
L += ["li x30, 0x80010000"] + [f"sw x{i}, {4*i}(x30)" for i in range(1, 29)] + ["li x29, 0x80001000", "li x28, 1", "sw x28, 0(x29)", "1: j 1b"]
print(".option norvc\n.option norelax\n.globl _start\n_start: j go\n.org 0x1100\ngo:\n" + "\n".join(L))
