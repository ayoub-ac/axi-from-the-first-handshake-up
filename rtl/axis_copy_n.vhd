library ieee;
use ieee.std_logic_1164.all;

-- One stream for N receivers (Exercise 4.5).
entity axis_copy_n is
  generic (N : positive := 3);
  port (clk, rst      : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tvalid : out std_logic_vector(N - 1 downto 0);
        m_axis_tready : in  std_logic_vector(N - 1 downto 0));
end entity;

architecture rtl of axis_copy_n is
  -- [body
  signal had : std_logic_vector(N - 1 downto 0) := (others => '0');
  signal ok  : std_logic_vector(N - 1 downto 0);
begin
  m_axis_tvalid <= s_axis_tvalid and not had;
  ok            <= had or m_axis_tready;
  s_axis_tready <= and ok;

  process (clk)
  begin
    if rising_edge(clk) then
      if s_axis_tvalid = '1' then
        had <= (others => '0') when s_axis_tready = '1' else ok;
      end if;
      if rst = '1' then
        had <= (others => '0');
      end if;
    end if;
  end process;
  -- ]body
end architecture;
