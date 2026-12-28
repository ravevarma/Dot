#!/bin/bash
# need_scl.sh STEP : preflight for foundry steps. Stops unless the licensed kit is really there.
K=${SCL_KIT:-}; miss=0; for f in tech.lef stdcells.lef stdcells_ss.lib stdcells_tt.lib stdcells_ff.lib stdcells.v stdcells.gds stdcells.cdl io.lef io.lib io.gds sram_2kx32.lef sram_2kx32_ss.lib sram_2kx32.gds rc_min.table rc_max.table drc.deck lvs.deck antenna.deck pad_esd_manual.pdf; do
  [ -n "$K" ] && [ -s "$K/$f" ] || { echo "  missing: $f"; miss=$((miss+1)); }; done
[ $miss = 0 ] || { echo "BLOCKED $1: $miss licensed SCL files are missing (set SCL_KIT). Nothing was run and nothing passed."; exit 3; }
echo "BLOCKED $1: files found, but no SCL flow has ever been written or qualified against a real kit. An engineer must do that first."; exit 3
