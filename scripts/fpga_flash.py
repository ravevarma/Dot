#!/usr/bin/env python3
"""fpga_flash.py PROGRAM.bin OUT.hex : boot image with header and checksums, 8 KiB, for the flash made of block memory."""
import struct, sys
b = open(sys.argv[1], "rb").read(); b += b"\0" * (-len(b) % 4); w = struct.unpack("<%dI" % (len(b) // 4), b); a, c = 1, 0
for x in w: a = (a + x) & 0xffffffff; c = (c + a) & 0xffffffff
m = struct.pack("<4I", 0x31544F44, len(b), a, c) + b
if len(m) > 8192: sys.exit(f"FAIL image has {len(m)} bytes, 8192 fit")
open(sys.argv[2], "w").write("".join("%02x\n" % x for x in m.ljust(8192, b"\xff"))); print("flash image", len(m), "bytes of 8192")
