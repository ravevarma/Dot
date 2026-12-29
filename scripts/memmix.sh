#!/bin/bash
# memmix.sh : CPU, DMA and self-test fight for the SRAM (10 seeds), then planted memory faults must be found.
set -eu -o pipefail; O=build/mm; L=reports/memmix.log; mkdir -p $O; : > $L
verilator --binary --timing -j 2 -O3 -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -Wno-MULTIDRIVEN --top-module tb_memmix --Mdir $O -o mm tb/tb_memmix.sv rtl/*.v rtl/gen/*.v > $O.log 2>&1 || { grep -m5 rror $O.log; exit 1; }
for s in $(seq 1 10); do timeout 300 $O/mm +verilator+seed+$s +faults | grep -E "PASS|found|MISSED|CHECKER" > $O/r; grep -q PASS $O/r && ! grep -qE "MISSED|CHECKER" $O/r && [ "$(grep -c found $O/r)" = 12 ] || { cat $O/r; exit 1; }; echo "seed $s: $(head -1 $O/r); planted faults found: 12 of 12" | tee -a $L; done
[ "$(sed "s/^seed [0-9]*//" $L | sort -u | wc -l)" = 10 ] || { echo "FAIL seeds are not independent"; exit 1; }
