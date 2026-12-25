"""xbar_top.py - writes rtl/axi_xbar.vhd: the crossbar with one port for each wire, as Vivado and the tests want it: python tools/xbar_top.py"""
import os

AX = [("id", 4), ("addr", 32), ("len", 8), ("size", 3), ("burst", 2), ("valid", 1)]
CH = {"aw": (AX, "in"), "w": ([("data", 32), ("strb", 4), ("last", 1), ("valid", 1)], "in"), "b": ([("id", 4), ("resp", 2), ("valid", 1)], "out"),
      "ar": (AX, "in"), "r": ([("id", 4), ("data", 32), ("resp", 2), ("last", 1), ("valid", 1)], "out")}
FLIP = {"in": "out", "out": "in"}
ports, body = [], []
for side, inner in (("s", "m"), ("m", "s")):              # our slave ports belong to the masters
    for k in (0, 1):
        for ch, (fields, way) in CH.items():
            way = way if side == "s" else FLIP[way]
            for f, n in fields:
                n = 3 if f == "id" and side == "s" else n          # bit 3 belongs to the crossbar
                ports.append(f"        {f'{side}{k}_axi_{ch}{f}':<15}: {way:<3} std_logic" + (f"_vector({n - 1} downto 0)" if n > 1 else ""))
            ports.append(f"        {f'{side}{k}_axi_{ch}ready':<15}: {FLIP[way]:<3} std_logic")
            pad, cut = ("'0' & ", "(2 downto 0)") if side == "s" else ("", "")
            if way == "in":
                body += [f"  {inner}_{ch}({k}).{f} <= {pad if f == 'id' else ''}{side}{k}_axi_{ch}{f};" for f, _ in fields] + [f"  {side}{k}_axi_{ch}ready <= {inner}_{ch}rdy({k});"]
            else:
                body += [f"  {side}{k}_axi_{ch}{f} <= {inner}_{ch}({k}).{f}{cut if f == 'id' else ''};" for f, _ in fields] + [f"  {inner}_{ch}rdy({k}) <= {side}{k}_axi_{ch}ready;"]
ports[-1] += ");"
text = """library ieee;
use ieee.std_logic_1164.all;
use work.axi_pkg.all;

-- made by tools/xbar_top.py, do not edit
entity axi_xbar is
  port (clk, rst       : in  std_logic;
""" + ";\n".join(ports) + """
end entity;

architecture rtl of axi_xbar is
  signal m_aw, m_ar, s_aw, s_ar : ax_v(0 to 1);
  signal m_w, s_w : w_v(0 to 1);
  signal m_b, s_b : b_v(0 to 1);
  signal m_r, s_r : r_v(0 to 1);
  signal m_awrdy, m_wrdy, m_brdy, m_arrdy, m_rrdy : std_logic_vector(0 to 1);
  signal s_awrdy, s_wrdy, s_brdy, s_arrdy, s_rrdy : std_logic_vector(0 to 1);
begin
""" + "\n".join(body) + """
  wr : entity work.axi_xbar_wr
    port map (clk, rst, m_aw, m_awrdy, m_w, m_wrdy, m_b, m_brdy, s_aw, s_awrdy, s_w, s_wrdy, s_b, s_brdy);
  rd : entity work.axi_xbar_rd
    port map (clk, rst, m_ar, m_arrdy, m_r, m_rrdy, s_ar, s_arrdy, s_r, s_rrdy);
end architecture;
"""
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "rtl", "axi_xbar.vhd"), "w", newline="\n").write(text)
