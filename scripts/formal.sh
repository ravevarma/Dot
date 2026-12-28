#!/bin/bash
# formal.sh : unbounded proofs with ABC's PDR engine. "proved" = holds in every reachable state, for ever.
# Each proof is also run on a version with a planted false claim, to show that the setup can fail (no vacuous proof).
set -u; ulimit -v 5000000; mkdir -p build/fv; R=reports/formal.log; : > $R; rc=0
prove() { yosys -q -p "read_verilog -formal $3; prep -top $2 -flatten; memory_map; async2sync; setundef -undriven -init -zero; opt -full; dffunmap; opt_clean; techmap; abc -g AND -fast; opt_clean; aigmap; write_aiger -zinit -map build/fv/$1.map build/fv/$1.aig" > build/fv/$1.ys 2>&1 || { tail -2 build/fv/$1.ys; return 3; }
  yosys-abc -c "read_aiger build/fv/$1.aig; fold; strash; dc2; print_stats; pdr -T ${LIMIT:-1500}" > build/fv/$1.abc 2>&1; if grep -q "Property proved" build/fv/$1.abc; then return 0; elif grep -q "asserted in frame" build/fv/$1.abc; then return 1; else return 2; fi; }
run() { prove $1 $2 "$3"; a=$?; mkdir -p build/fv/bad; f=$(echo $3 | cut -d' ' -f1); sed "$4" $f > build/fv/bad/$1.v; cmp -s $f build/fv/bad/$1.v && { echo "planting failed $1"; rc=1; return; }; prove $1_bad $2 "build/fv/bad/$1.v $(echo $3 | cut -d' ' -f2-)"; b=$?
  t=("PROVED without time limit" "COUNTEREXAMPLE" "UNDECIDED" "BUILD ERROR"); echo "$1 | ${t[$a]} | planted false claim: $([ $b = 1 ] && echo refuted as it should be || echo "NOT refuted (${t[$b]})")" | tee -a $R; [ $a = 0 ] && [ $b = 1 ] || rc=1; }
run fifo fv_fifo "formal/fv_fifo.v rtl/peripherals.v rtl/tech_cells.v" 's/assert (n <= 8)/assert (n <= 7)/'
run intc fv_intc "formal/fv_intc.v rtl/peripherals.v rtl/tech_cells.v" 's/assert (iq <= 8)/assert (iq <= 7)/'
run bus fv_bus "formal/fv_bus.v rtl/bus_interconnect.v rtl/gen/csr_access.v" 's/assert (stbs <= T)/assert (stbs < T)/'
run timer fv_timer "formal/fv_timer.v rtl/peripherals.v rtl/tech_cells.v" 's/else if (t) r <= r + 1;/else if (t) r <= r + 2;/'
exit $rc
