#!/usr/bin/env bash
# bash /path/to/run_round2.sh /path/to/Dot [--reproduce]
set -euo pipefail
D=$(cd "$(dirname "$0")" && pwd)
cd "${1:?provide path to Dot repository}"
if [[ -d .git ]]; then git rev-parse HEAD; fi
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
bad=0
for id in 01 02 03 04 05; do
 top="R2_$id"
 case "$id" in
 01) control=early; files=(rtl/bus_interconnect.v rtl/gen/csr_access.v);;
 02) control=startonly;;
 03) control=enabled;;
 04) control=scratch;;
 05) control=earlier;;
 esac
 if [[ "$id" != 01 ]]; then files=("$D/core_fixture.sv" rtl/*.v rtl/gen/csr_access.v); fi
 echo "=== $top control +$control ==="
 iverilog -g2012 -s "$top" -o "$out/test" "$D/tb_$top.sv" "${files[@]}"
 timeout 15 vvp "$out/test" "+$control"
 if [[ "$id" == 05 ]]; then timeout 15 vvp "$out/test" +low; fi
 echo "=== $top trigger ==="
 rc=0
 timeout 15 vvp "$out/test" >"$out/log" 2>&1 || rc=$?
 cat "$out/log"
 if [[ "${2:-}" == --reproduce ]]; then
   if [[ "$rc" != 1 ]] || ! grep -q "FATAL: .* R2-$id " "$out/log"; then bad=1; fi
 elif [[ "$rc" != 0 ]] || ! grep -q '^PASS ' "$out/log"; then bad=1; fi
done
exit "$bad"
