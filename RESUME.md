# Where to continue
Done: phases 1 to 4 as far as open tools and public data allow. State of every check: `docs/GATES.md`.
Next, in this order:
1. FPGA trial: replace `rtl/tech_cells.v` and the SRAM model by FPGA versions. Not started.
2. Functional coverage bins; netlist equivalence; scan insertion in the public library (it has scan flip-flops). Not started.
3. Scan, bypass and MBIST timing constraints. Only functional and JTAG exist.
4. With an SCL kit: `export SCL_KIT=...`, then `make place` lists what is missing. The SCL flow itself must still be written.
Reproduce: `make smoke`; `make regression formal cdc` with RISCV_TESTS and MINI set; `make synth gatesim gf-layout` with GF180 set (about one hour).
Seeds used: 1 to 100 (chip), 1 to 5 (bus), 1 to 60 (CPU programs).
Tools: Yosys 0.33, Verilator 5.020, Icarus, OpenROAD Python package, OpenROAD-flow-scripts ab3f839e.
