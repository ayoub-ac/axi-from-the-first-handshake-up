library ieee;
use ieee.std_logic_1164.all;

-- Any sender that keeps the rules, any receiver, and one of our blocks
-- between them: WHICH = 0 fifo, 1 up, 2 down, 3 mux, 4 copy
entity axis_rules is
  generic (WHICH : natural := 0; PACKETS : natural := 0);
  port (clk, rst : in std_logic;
        d        : in std_logic_vector(31 downto 0);
        k        : in std_logic_vector(3 downto 0);
        l, u     : in std_logic_vector(1 downto 0);
        v, r     : in std_logic_vector(1 downto 0));
end entity;

architecture formal of axis_rules is
  signal md : std_logic_vector(31 downto 0) := (others => '0');
  signal mk : std_logic_vector(3 downto 0) := "1111";
  signal ml : std_logic := '0';
  signal mv : std_logic_vector(1 downto 0) := "00";
  signal sr : std_logic_vector(1 downto 0) := "00";
begin
  g0 : if WHICH = 0 generate
    dut : entity work.axis_fifo
      generic map (AW => 2, DW => 8, PACKETS => PACKETS = 1)
      port map (clk, rst, d(7 downto 0), k(0 downto 0), l(0), u(0), v(0),
                sr(0), md(7 downto 0), mk(0 downto 0), ml, mv(0), r(0),
                open, open);
  end generate;
  g1 : if WHICH = 1 generate
    dut : entity work.axis_up
      port map (clk, rst, d(7 downto 0), l(0), v(0), sr(0), md, mk, ml,
                mv(0), r(0));
  end generate;
  g2 : if WHICH = 2 generate
    dut : entity work.axis_down
      port map (clk, rst, d, k, l(0), v(0), sr(0), md(7 downto 0), ml,
                mv(0), r(0));
  end generate;
  g3 : if WHICH = 3 generate
    dut : entity work.axis_mux generic map (N => 2, DW => 8)
      port map (clk, rst, d(15 downto 0), k(1 downto 0), l, v, sr,
                md(7 downto 0), mk(0 downto 0), ml, mv(0), r(0));
  end generate;
  g4 : if WHICH = 4 generate
    dut : entity work.axis_copy
      port map (clk, rst, v(0), sr(0), mv, r);
  end generate;

  -- [rules
  default clock is rising_edge(clk);

  -- what the senders promise
  a0 : assume always {v(0) and not sr(0) and not rst} |=>
    v(0) = '1' and l(0) = prev(l(0)) and u(0) = prev(u(0));
  a1 : assume always {v(1) and not sr(1) and not rst} |=>
    v(1) = '1' and l(1) = prev(l(1));
  a2 : assume always
    {(v(0) and not sr(0) and not rst) or (v(1) and not sr(1) and not rst)}
    |=> d = prev(d) and k = prev(k);

  -- what the block must do
  p0 : assert always {mv(0) and not r(0) and not rst} |=>
    mv(0) = '1' and ml = prev(ml) and mk = prev(mk);
  p1 : assert always {mv(1) and not r(1) and not rst} |=> mv(1) = '1';
  -- ]rules
  gd : if WHICH /= 4 generate
    p2 : assert always {mv(0) and not r(0) and not rst} |=> md = prev(md);
  end generate;
end architecture;
