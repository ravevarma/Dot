#!/bin/bash
# special.sh : one-off full-chip cases. Each must print its own PASS.
set -u; T=build/vl/tb_vl; L=reports/special.log; : > $L; rc=0; F="python3 scripts/fwtool.py flash"
t() { n=$1; shift; r=$(timeout 900 $T "$@" 2>&1 | grep -aE "^(PASS|FAIL)" | head -1); echo "$n: ${r:-FAIL no result}" | tee -a $L; [[ $r == PASS* ]] || rc=1; }
$F build/app_regs.bin build/s1.hex 1; t "all 12288 register addresses" +seed=1 +flash=build/s1.hex +expect=KA +tmo=2500
$F build/app.bin build/s2.hex 5 corruptA; t "image A damaged, B used" +seed=5 +flash=build/s2.hex "+expect=KB?WWWP"
$F build/app.bin build/s3.hex 5 corruptAB; t "both images damaged, refused" +seed=5 +flash=build/s3.hex +expect=KE
$F build/app.bin build/s4.hex 1; t "planted SRAM fault found" +seed=1 +flash=build/s4.hex +memfault=1
$F build/app_bench.bin build/s5.hex 3; $T +seed=1 +flash=build/s5.hex +expect=KA +trace 2>&1 | grep -a SCRATCH1 | tail -3 | awk '{print $NF}' | paste -sd' ' | awk '{print "dot product of 256 INT8 pairs, clocks: loop "$1", unrolled "$2", dot4 "$3}' | tee -a $L; exit $rc
