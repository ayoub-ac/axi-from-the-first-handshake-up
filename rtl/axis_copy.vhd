library ieee;
use ieee.std_logic_1164.all;

-- One stream for two receivers. Each takes the word when it can.
entity axis_copy is
  port (clk, rst      : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tvalid : out std_logic_vector(1 downto 0);
        m_axis_tready : in  std_logic_vector(1 downto 0));
end entity;

architecture rtl of axis_copy is
  -- [body
  signal had : std_logic_vector(1 downto 0) := "00";  -- has its copy
  signal ok  : std_logic_vector(1 downto 0);
begin
  m_axis_tvalid <= (s_axis_tvalid and not had(1))
                   & (s_axis_tvalid and not had(0));
  ok            <= had or m_axis_tready;
  s_axis_tready <= ok(0) and ok(1);

  process (clk)
  begin
    if rising_edge(clk) then
      if s_axis_tvalid = '1' then
        had <= "00" when s_axis_tready = '1' else ok;
      end if;
      if rst = '1' then
        had <= "00";
      end if;
    end if;
  end process;
  -- ]body
end architecture;
