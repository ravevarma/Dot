#!/bin/bash
# build_vl.sh OUTDIR FILES... : fast event-accurate system simulator (Verilator --timing)
set -eu; O=$1; shift; mkdir -p $O
verilator --binary --timing -j 2 -O3 -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -Wno-MULTIDRIVEN --top-module tb_soc_top --Mdir $O -o tb_vl tb/models.sv tb/tb_soc_top.sv "$@" > $O.log 2>&1 || { grep -m5 rror $O.log; exit 1; }
