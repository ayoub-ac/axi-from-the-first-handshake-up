library ieee;
use ieee.std_logic_1164.all;

-- Two senders share one stream
entity bug03 is
  port (clk, rst : in  std_logic;
        s_data   : in  std_logic_vector(15 downto 0);
        s_last   : in  std_logic_vector(1 downto 0);
        s_valid  : in  std_logic_vector(1 downto 0);
        s_ready  : out std_logic_vector(1 downto 0);
        m_data   : out std_logic_vector(7 downto 0);
        m_last   : out std_logic;
        m_valid  : out std_logic;
        m_ready  : in  std_logic);
end entity;

architecture rtl of bug03 is
  signal who : natural range 0 to 1 := 0;
  signal inside : std_logic := '0';            -- of a packet     --! good
begin
  m_data  <= s_data(7 downto 0) when who = 0 else s_data(15 downto 8);
  m_last  <= s_last(who);
  m_valid <= s_valid(who);
  s_ready <= '0' & m_ready when who = 0 else m_ready & '0';

  -- [choose
  process (clk)
  begin
    if rising_edge(clk) then
      if m_valid = '0' then                                  --! bad
        who <= 1 - who;                -- it has nothing     --! bad
      elsif m_ready = '1' and m_last = '1' then              --! bad
        who <= 1 - who;                -- the other one's turn --! bad
      end if;                                                --! bad
      if m_valid = '1' then                                  --! good
        inside <= not (m_ready and m_last);                  --! good
      end if;                                                --! good
      if (m_valid and m_ready and m_last) = '1'              --! good
         or (m_valid = '0' and inside = '0') then            --! good
        who <= 1 - who;                                      --! good
      end if;                                                --! good
    end if;
  end process;
  -- ]choose
end architecture;
