library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Four bytes become one word; the last word of a packet may be shorter.
entity axis_up is
  port (clk, rst      : in  std_logic;
        s_axis_tdata  : in  std_logic_vector(7 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tdata  : out std_logic_vector(31 downto 0)
                            := (others => '0');
        m_axis_tkeep  : out std_logic_vector(3 downto 0) := "0000";
        m_axis_tlast  : out std_logic := '0';
        m_axis_tvalid : out std_logic := '0';
        m_axis_tready : in  std_logic);
end entity;

architecture rtl of axis_up is
  signal lane : natural range 0 to 3 := 0;
begin
  -- [body
  s_axis_tready <= not m_axis_tvalid or m_axis_tready;

  process (clk)
  begin
    if rising_edge(clk) then
      if m_axis_tready = '1' then
        m_axis_tvalid <= '0';
      end if;
      if s_axis_tvalid = '1' and s_axis_tready = '1' then
        if lane = 0 then
          m_axis_tkeep <= "0001";
          m_axis_tdata <= x"000000" & s_axis_tdata;
        else
          m_axis_tkeep(lane) <= '1';
          m_axis_tdata(8 * lane + 7 downto 8 * lane) <= s_axis_tdata;
        end if;
        m_axis_tlast <= s_axis_tlast;
        if lane = 3 or s_axis_tlast = '1' then
          m_axis_tvalid <= '1';                    -- the word is complete
          lane          <= 0;
        else
          lane <= lane + 1;
        end if;
      end if;
      if rst = '1' then
        m_axis_tvalid <= '0';
        lane          <= 0;
      end if;
    end if;
  end process;
  -- ]body
end architecture;
