#!/usr/bin/env bash
# bash run_round3.sh /path/to/Dot [--reproduce]     needs a built boot ROM (rtl/gen/boot_rom.v is in the repository)
# Without --reproduce every control and every trigger must pass. With it (old design) controls pass and triggers fail with their own message.
set -euo pipefail
D=$(cd "$(dirname "$0")" && pwd); cd "${1:?path to Dot repository}"; out=$(mktemp -d); trap 'rm -rf "$out"' EXIT; bad=0
for id in 01 02 03 04 05; do
 src=("$D/tb_R3_$id.sv" "$D/r3_fixture.sv" rtl/*.v rtl/gen/csr_access.v); opt=()
 case $id in 01) c="+awake"; opt=(-DR3_ROM);; 02) c="+tckruns"; opt=(-DR3_ROM);; 03) c="+div=16"; src=("$D/tb_R3_03.sv" rtl/peripherals.v rtl/tech_cells.v);; 04) c="+early"; src=("$D/tb_R3_04.sv" rtl/peripherals.v rtl/tech_cells.v);; 05) c="+nointerrupt"; src+=(rtl/gen/boot_rom.v);; esac
 iverilog -g2012 "${opt[@]}" -s "R3_$id" -o "$out/t" "${src[@]}"
 echo "=== R3-$id control $c ==="; timeout 300 vvp -n "$out/t" "$c" | tee "$out/log"; grep -q '^PASS ' "$out/log" || bad=1
 echo "=== R3-$id trigger ==="; rc=0; timeout 300 vvp -n "$out/t" > "$out/log" 2>&1 || rc=$?; cat "$out/log"
 if [[ "${2:-}" == --reproduce ]]; then [[ $rc == 1 ]] && grep -q "FATAL: .* R3-$id " "$out/log" || bad=1
 else [[ $rc == 0 ]] && grep -q '^PASS ' "$out/log" || bad=1; fi
done
exit $bad
