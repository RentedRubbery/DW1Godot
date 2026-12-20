#!/usr/bin/env python3
"""Disassemble a Miles AIL3 .MDI driver (16-bit x86) with ndisasm and collapse the compiler's
"push imm" idiom (push ax / push bp / mov bp,sp / mov [bp+2],imm / pop bp) into one line.
Usage: tools/disasm_mdi.py data/DRIVERS/MT32MPU.MDI > mt32mpu.asm
File offsets equal the driver's own addresses (it loads at 0). Requires `ndisasm` (nasm)."""
import subprocess, sys
lines = subprocess.run(["ndisasm", "-b", "16", "-o", "0x133", "-e", "0x133", sys.argv[1]],
                       capture_output=True, text=True, check=True).stdout.splitlines()
out, i = [], 0
while i < len(lines):
    w = lines[i:i + 5]
    if (len(w) == 5 and w[0].split()[2:] == ["push", "ax"] and w[1].endswith("push bp")
            and "mov bp,sp" in w[2] and "mov word [bp+0x2]," in w[3] and w[4].endswith("pop bp")):
        out.append(w[0].split()[0] + "  PUSH " + w[3].split("mov word [bp+0x2],")[1])
        i += 5
    else:
        out.append(lines[i]); i += 1
print("\n".join(out))
