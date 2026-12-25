"""regmap.py - writes the VHDL package, the C header and the table of a register description.

    python tools/regmap.py rtl/drive.regs
"""
import os
import re
import sys
import textwrap

BOOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


# [read
def read(path):
    regs = []
    for line in open(path, encoding="utf-8"):
        if line[0] == "#" or not line.strip():
            continue
        if line[0] == " ":                                   # a bit of the last register
            bit, name, text = line.split(None, 2)
            regs[-1]["bits"].append((int(bit), name, text.strip()))
        else:
            offset, name, access, reset, *text = line.split(None, 4)
            regs.append({"offset": int(offset, 0), "name": name, "access": access, "reset": int(reset, 0),
                         "text": text[0].strip() if text else "", "bits": []})
    offsets = [r["offset"] for r in regs]
    assert offsets == sorted(set(offsets)) and all(o % 4 == 0 for o in offsets), "offsets"
    return regs
# ]read


def write(name, text):
    with open(os.path.join(BOOK, name), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def main(path):
    unit = os.path.basename(path).split(".")[0]
    regs = read(path)
    u = unit.upper()
    note = f"made from {unit}.regs by regmap.py, do not edit"
    v = [f"-- {unit}_map.vhd - {note}", "library ieee;", "use ieee.std_logic_1164.all;", "", f"package {unit}_map is"]
    c = [f"// {unit}.h - {note}", "#pragma once", '#include "zynq.h"', "", f"#ifndef {u}_BASE", f"#define {u}_BASE 0x43C00000", "#endif", ""]
    for r in regs:
        v.append(f"  constant {'A_' + r['name']:<20}: natural := 16#{r['offset']:02X}#;")
        v.append(f"  constant {'R_' + r['name']:<14}: std_logic_vector(31 downto 0) := x\"{r['reset']:08X}\";")
        v += [f"  constant {'B_' + r['name'] + '_' + b:<20}: natural := {k};" for k, b, _ in r["bits"]]
        c.append(f"#define {u}_{r['name']:<12} REG({u}_BASE + 0x{r['offset']:02X})")
    v += ["end package;", ""]
    c.append("")
    for r in regs:
        if r["bits"]:
            words = ", ".join(f"{r['name']}_{b}\u00a0=\u00a01\u00a0<<\u00a0{k}" for k, b, _ in r["bits"])
            c.append("enum { " + textwrap.fill(words, 71, subsequent_indent=" " * 7, initial_indent=" " * 7, break_long_words=False).strip() + " };")
    c = "\n".join(c).replace("\u00a0", " ") + "\n"
    t = ["| Offset | Register | Access | Reset | Meaning |", "|---|---|---|---|---|"]
    for r in regs:
        bits = "; ".join(f"bit {k} {b}: {s}" for k, b, s in r["bits"])
        t.append(f"| 0x{r['offset']:02X} | `{r['name']}` | {r['access']} | {r['reset'] if r['reset'] < 1e6 else hex(r['reset'])} | {'; '.join(x for x in (r['text'], bits) if x)} |")
    write(f"rtl/{unit}_map.vhd", "\n".join(v))
    write(f"sw/{unit}.h", c)
    os.makedirs(os.path.join(BOOK, "results"), exist_ok=True)
    write(f"results/{unit}_map.md", "\n".join(t) + "\n")
    print(f"{len(regs)} registers, {sum(len(r['bits']) for r in regs)} bits")


if __name__ == "__main__":
    main(sys.argv[1])
