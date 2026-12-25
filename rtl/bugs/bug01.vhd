library ieee;
use ieee.std_logic_1164.all;

-- One register stage of a stream
entity bug01 is
  port (clk, rst : in  std_logic;
        s_data   : in  std_logic_vector(7 downto 0);
        s_valid  : in  std_logic;
        s_ready  : out std_logic;
        m_data   : out std_logic_vector(7 downto 0) := x"00";
        m_valid  : out std_logic := '0';
        m_ready  : in  std_logic);
end entity;

architecture rtl of bug01 is
begin
  -- [stage
  s_ready <= m_ready or not m_valid;

  process (clk)
  begin
    if rising_edge(clk) then
      if s_valid = '1' then                      --! bad
      if s_valid = '1' and s_ready = '1' then    --! good
        m_data  <= s_data;
        m_valid <= '1';
      elsif m_ready = '1' then
        m_valid <= '0';
      end if;
    end if;
  end process;
  -- ]stage
end architecture;
