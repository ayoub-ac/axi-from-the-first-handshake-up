library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Rules of single blocks (exercises of Chapter 5):
-- WHICH = 0 fifo shows its word, 1 up fills its words, 2 mux is fair
entity more_rules is
  generic (WHICH : natural := 0);
  port (clk, rst : in std_logic;
        d        : in std_logic_vector(15 downto 0);
        l, v     : in std_logic_vector(1 downto 0);
        r        : in std_logic);
end entity;

architecture formal of more_rules is
  signal md : std_logic_vector(31 downto 0) := (others => '0');
  signal mk : std_logic_vector(3 downto 0) := "1111";
  signal ml, mv : std_logic := '0';
  signal sr : std_logic_vector(1 downto 0) := "00";
begin
  default clock is rising_edge(clk);
  assume always {v(0) and not sr(0) and not rst} |=>
    v(0) = '1' and l(0) = prev(l(0));
  assume always {v(1) and not sr(1) and not rst} |=>
    v(1) = '1' and l(1) = prev(l(1));

  g0 : if WHICH = 0 generate
    signal count : unsigned(2 downto 0);
  begin
    dut : entity work.axis_fifo generic map (AW => 2, DW => 8)
      port map (clk, rst, d(7 downto 0), "1", l(0), '0', v(0), sr(0),
                md(7 downto 0), mk(0 downto 0), ml, mv, r, count, open);
    -- [shows
    p0 : assert always
      {count /= 0 and r = '0' and rst = '0'; r = '0' and rst = '0'}
      |-> mv = '1';
    -- ]shows
  end generate;

  g1 : if WHICH = 1 generate
    dut : entity work.axis_up
      port map (clk, rst, d(7 downto 0), l(0), v(0), sr(0), md, mk, ml,
                mv, r);
    -- [keep
    p0 : assert always mv = '1' and ml = '0' -> mk = "1111";
    p1 : assert always mv = '1' -> mk = "1111" or mk = "0111"
                                   or mk = "0011" or mk = "0001";
    -- ]keep
  end generate;

  g2 : if WHICH = 2 generate
    signal passed : unsigned(1 downto 0) := "00";
  begin
    dut : entity work.axis_mux generic map (N => 2, DW => 8)
      port map (clk, rst, d, "11", l, v, sr, md(7 downto 0),
                mk(0 downto 0), ml, mv, r);
    -- [fair
    -- packets of sender 0 that have ended while sender 1 waits
    process (clk)
    begin
      if rising_edge(clk) then
        if (v(1) and not sr(1) and not rst) = '0' then
          passed <= "00";
        elsif (v(0) and sr(0) and l(0)) = '1' and passed /= 3 then
          passed <= passed + 1;
        end if;
      end if;
    end process;
    p0 : assert always passed <= 1;
    -- ]fair
  end generate;
end architecture;
