library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- The payload of a UDP packet: everything behind the 42 bytes of header
entity bug11 is
  port (clk, rst : in  std_logic;
        s_data   : in  std_logic_vector(7 downto 0);
        s_last   : in  std_logic;
        s_valid  : in  std_logic;
        m_data   : out std_logic_vector(7 downto 0) := x"00";
        m_last   : out std_logic := '0';
        m_valid  : out std_logic := '0');
end entity;

architecture rtl of bug11 is
  signal n     : unsigned(10 downto 0) := (others => '0');
  signal total : unsigned(15 downto 0) := (others => '0');   --! good
begin
  process (clk)
  begin
    if rising_edge(clk) then
      -- [payload
      m_valid <= '0';
      if s_valid = '1' then
        n <= n + 1 when s_last = '0' else (others => '0');
        if n = 16 or n = 17 then           -- length in the IP header --! good
          total <= total(7 downto 0) & unsigned(s_data);      --! good
        end if;                                               --! good
        if n >= 42 then                                       --! bad
        if n >= 42 and n < 14 + total then                    --! good
          m_data  <= s_data;
          m_last  <= s_last;                                  --! bad
          m_last  <= '1' when n = 13 + total else '0';        --! good
          m_valid <= '1';
        end if;
      end if;
      -- ]payload
    end if;
  end process;
end architecture;
