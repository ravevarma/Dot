#!/bin/bash
# doctor.sh : lists tools and versions. Fails if a tool needed for "make smoke" is missing.
rc=0; v() { if command -v $1 >/dev/null; then printf "  %-28s %s\n" $1 "$($2 2>&1 | head -1 | cut -c1-70)"; else printf "  %-28s MISSING%s\n" $1 "${3:+ (optional: $3)}"; [ -n "$3" ] || rc=1; fi; }
v python3 "python3 --version"; v iverilog "iverilog -V"; v verilator "verilator --version"; v yosys "yosys -V"; v riscv64-unknown-elf-gcc "riscv64-unknown-elf-gcc --version"; v make "make --version"
v yosys-abc "echo present" "formal"; python3 -c "import openroad" 2>/dev/null && echo "  openroad (python)            present" || echo "  openroad (python)            MISSING (optional: timing and layout study)"
echo "  SCL 180 nm kit               ${SCL_KIT:-MISSING: every foundry target will fail on purpose}"; exit $rc
