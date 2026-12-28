# DOT-180 v2.0 candidate
RISC-V controller with an INT8 unit, written for a future 180 nm test chip. **Manufacturing status: HOLD.** Read `docs/FOUNDRY_BLOCKERS.md`.

Ubuntu, or WSL on Windows:

    sudo apt install make python3 iverilog verilator yosys gcc-riscv64-unknown-elf
    make smoke          # a few minutes: lint, blocks, 10 random full-chip runs
    make regression     # about 15 minutes. Needs riscv-tests and mini-rv32ima, set RISCV_TESTS and MINI
    make formal cdc

Foundry targets (`make drc`, `make lvs`, ...) stop with BLOCKED unless a licensed kit is present. That is intended.

`verification/` holds deliberately broken files for testing the checkers. Never build a chip from it.
Reviewers: read `REVIEW.md`. External test suites go into `ext/` (see `LICENCES.md`).

Start reading: `docs/01_SPECIFICATION.md`, then `rtl/soc_core.v`, `rtl/bus_interconnect.v`, `fw/rom.c`.
