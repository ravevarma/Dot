# gf_pdn.tcl : power grid for the PUBLIC GF180MCU study. Metal1 follows the cell rows, Metal4 and Metal5 carry the straps.
# The library's own recipe splits the Metal3 via pads 0.56 um apart, which leaves 0.04 um gaps where the foundry rule M3.2a asks for 0.28:
# 31,036 violations, invisible to the router, found by the foundry deck (R5-03). Here the pads stay in one piece.
set_voltage_domain -name {CORE} -power {VDD} -ground {VSS}
define_pdn_grid -name {block} -voltage_domains {CORE} -pins {Metal5}
add_pdn_stripe -grid {block} -layer {Metal1} -width {0.900} -pitch {5.040} -offset {0} -followpins
add_pdn_stripe -grid {block} -layer {Metal4} -width {4.480} -spacing {0.56} -pitch {44.8} -offset {22.4}
add_pdn_stripe -grid {block} -layer {Metal5} -width {4.480} -pitch {89.6} -offset {44.8}
add_pdn_connect -grid {block} -layers {Metal1 Metal4} -max_columns {5} -ongrid {Metal2 Metal3 Metal4}
add_pdn_connect -grid {block} -layers {Metal4 Metal5}
