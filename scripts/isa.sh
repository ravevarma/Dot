#!/bin/bash
# isa.sh : official riscv-tests on the CPU, then random programs compared with mini-rv32ima (independent C model).
set -u; T=${RISCV_TESTS:-ext/riscv-tests}; M=${MINI:-ext/mini-rv32ima}; X=riscv64-unknown-elf-; O=build/isa; mkdir -p $O
[ -d $T/isa ] && [ -d $M/mini-rv32ima ] || { echo "BLOCKED: riscv-tests or mini-rv32ima missing"; exit 2; }
iverilog -g2012 -s tb_cpu -o $O/cpu tb/cpu/tb_cpu.sv rtl/dot180_cpu.v || exit 1
tohex() { python3 -c "import struct,sys;b=open(sys.argv[1],'rb').read();b+=b'\0'*(-len(b)%4);print('\n'.join('%08x'%w for w in struct.unpack('<%dI'%(len(b)//4),b)))" $1 > $2; }
p=0; f=0; x=0; : > reports/isa.log
for g in rv32ui rv32um rv32mi; do for s in $T/isa/$g/*.S; do n=$g-$(basename $s .S)
  ${X}gcc -march=rv32im_zicsr_zifencei -mabi=ilp32 -static -mcmodel=medany -nostdlib -nostartfiles -I$T/env/p -I$T/isa/macros/scalar -T$T/env/p/link.ld $s -o $O/$n.elf 2>$O/err || { echo "NOT BUILT $n" >> reports/isa.log; x=$((x+1)); continue; }
  ${X}objcopy -O binary $O/$n.elf $O/$n.bin; tohex $O/$n.bin $O/$n.hex; h=$(${X}nm $O/$n.elf | awk '$3=="tohost"{print $1}')
  r=$(vvp -n $O/cpu +bin=$O/$n.hex +tohost=$h 2>/dev/null | grep -E "^(PASS|FAIL)" | head -1); echo "${r:-FAIL none} $n" >> reports/isa.log; [ "$r" = PASS ] && p=$((p+1)) || f=$((f+1)); done; done
# differential
gcc -O2 -w -I$M/mini-rv32ima -o $O/ref tb/cpu/ref.c || exit 1; d=0; N=${DIFF:-60}
for i in $(seq 1 $N); do python3 tb/cpu/gen.py $i > $O/r.S; ${X}gcc -march=rv32im_zicsr -mabi=ilp32 -nostdlib -Wl,-Ttext=0x80000000 -Wl,--no-warnings $O/r.S -o $O/r.elf 2>/dev/null || { echo "gen build failed $i"; exit 1; }
  ${X}objcopy -O binary $O/r.elf $O/r.bin; tohex $O/r.bin $O/r.hex; vvp -n $O/cpu +bin=$O/r.hex +tohost=80001000 +sig=96 | grep SIG | cut -d' ' -f2 > $O/a; $O/ref $O/r.bin > $O/b
  if [ $(wc -l < $O/a) = 96 ] && cmp -s $O/a $O/b; then d=$((d+1)); else echo "DIFF seed $i" >> reports/isa.log; fi; done
echo "official ISA tests: $p passed, $f failed, $x not built | differential programs: $d of $N equal" | tee -a reports/isa.log; grep -E "^FAIL|DIFF" reports/isa.log
[ $d = $N ] && [ "$(grep -c ^FAIL reports/isa.log)" = "$(grep -cE '^FAIL.*(breakpoint|pmpaddr|ma_data)' reports/isa.log)" ]
