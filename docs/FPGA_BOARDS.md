# Boards and prices, looked up on 29 December 2026
Prices change. Check stock and GST before paying. "Fits" uses the measured sizes in `docs/FPGA.md`.

| Board | FPGA | Fits | Price in India | Remarks |
|---|---|---|---|---|
| **EDGE Artix 7 (35T)**, Invent Logics, Chennai | XC7A35T-1 | 21 % logic, 24 % memory | Rs 15,500, listed in stock, free shipping | USB programmer and USB serial on board, 32 MB SDRAM, Vivado. **Best match** |
| Digilent Basys 3 | XC7A35T-1 | the same | about Rs 19,000 (guide), Rs 28,500 (Amazon.in) | no external RAM |
| Digilent Arty A7-100T | XC7A100T-1 | about 7 % logic | Rs 36,108 with GST (MG Super Labs), Rs 30,600 before GST (element14) | room for the bigger Dot chips later |
| Digilent Arty A7-35T | XC7A35T | the same | - | **retired by the maker, avoid** |
| ULX3S with ECP5 85F | LFE5U-85F-6 | 9 % logic, 12 % memory | Rs 19,100 plus Rs 10,461 for the 85F option (Fab.to.Lab) | the only one here fully routed with free tools |
| Sipeed Tang Nano 20K | GW2AR-18 | logic yes, clock gates no | Rs 3,389 to 3,695 | **did not route** in the free tool. Not recommended for this chip |

Sources: allaboutfpga.com, amazon.in, mgsuperlabs.co.in, in.element14.com, digilent.com, fabtolab.com, robu.in, rees52.com.

**Budget:** Rs 15,500 for the board. Keep about Rs 2,000 to 3,000 (an estimate, not a quote) for a small JTAG adapter, an I2C memory module and wires.
**Do not buy yet.** First Vivado must confirm 50 MHz on the XC7A35T, setup and hold. Vivado's free edition covers this chip.
