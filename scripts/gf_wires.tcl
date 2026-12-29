# gf_wires.tcl : wire values for placement and timing repair, PUBLIC GF180MCU study only. Measured, not guessed: total capacitance and
# resistance of all 22,964 routed signal nets of our round 3 layout, divided by their length (extraction decks wst and bst).
#   signal wst 2.10e-4 pF/um and 0.99 ohm/um (with vias), bst 1.61e-4 and 0.70. The values used before were 1.46e-4 and 0.23 for
#   both corners, so the optimiser saw wires 44 % too light, thought it was finished and left almost every gate at the weakest size.
# The slow corner gets 5 % more, because routed wires are longer than the estimate. The fast corner (hold) gets the light wires.
set_wire_rc -signal -corner ss -resistance 1.00 -capacitance 2.20E-04
set_wire_rc -signal -corner ff -resistance 0.70 -capacitance 1.60E-04
set_wire_rc -clock  -corner ss -resistance 1.05 -capacitance 2.00E-04
set_wire_rc -clock  -corner ff -resistance 0.75 -capacitance 1.47E-04
