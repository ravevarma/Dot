# R5-01: the gate equivalence proof must not accept different logic. ChatGPT's test from its review of 93e8d05, unchanged. Run from the repository root.
from pathlib import Path
import tempfile, subprocess
script=Path("scripts/equiv_gates.sh").resolve()
with tempfile.TemporaryDirectory() as td:
    p=Path(td)
    (p/"build/gates").mkdir(parents=True)
    (p/"build/gates/cells.v").write_text("module gf180mcu_fd_sc_mcu9t5v0__dffq_1(input D,CLK,output reg Q); always @(posedge CLK) Q<=D; endmodule\n")
    def design(data):
        s="module soc_core(a,b,clk,y);\ninput a;\ninput b;\ninput clk;\noutput y;\n"
        for i in range(3340):
            if i: s+=f"wire w{i};\n"
            s+=f"gf180mcu_fd_sc_mcu9t5v0__dffq_1 u{i} (.CLK(clk), .D({data if not i else 'a'}), .Q({'w'+str(i) if i else 'y'}));\n"
        return s+"endmodule\n"
    bad=[]
    for x,y in [('a','a'),('a','b'),('(a)','(b)')]:
        (p/'x.v').write_text(design(x))
        (p/'y.v').write_text(design(y))
        r=subprocess.run(['bash',str(script),'x.v','y.v'],cwd=p,capture_output=True,text=True)
        print(x,y,r.returncode,r.stdout[-420:],r.stderr[:160])
        if (r.returncode==0)!=(x==y): bad.append((x,y))
    (p/'pair.v').write_text(design('(a)').replace('module soc_core','module A')+
        design('(b)').replace('module soc_core','module B')+"""
module tb;
reg clk=0; wire u,v;
A one(1'b0,1'b1,clk,u);
B two(1'b0,1'b1,clk,v);
initial begin #1 clk=1; #1 $display("y_A=%b y_B=%b",u,v);
if ({u,v}!==2'b01) $fatal(1,"control"); $finish; end
endmodule
""")
    subprocess.run(['iverilog','-g2012','-s','tb','-o','sim','build/gates/cells.v','pair.v'],cwd=p,check=True)
    subprocess.run(['vvp','sim'],cwd=p,check=True)
    assert not bad,bad
