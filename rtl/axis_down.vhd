library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- One word becomes up to four bytes; bytes without keep are left out.
entity axis_down is
  port (clk, rst      : in  std_logic;
        s_axis_tdata  : in  std_logic_vector(31 downto 0);
        s_axis_tkeep  : in  std_logic_vector(3 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tdata  : out std_logic_vector(7 downto 0);
        m_axis_tlast  : out std_logic;
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic);
end entity;

architecture rtl of axis_down is
  signal data : std_logic_vector(31 downto 0) := (others => '0');
  signal keep : std_logic_vector(3 downto 0) := "0000";
  signal last : std_logic := '0';
begin
  -- [body
  m_axis_tdata  <= data(7 downto 0);
  m_axis_tvalid <= keep(0);
  m_axis_tlast  <= last and not keep(1);
  s_axis_tready <= not keep(0) or (m_axis_tready and not keep(1));

  process (clk)
  begin
    if rising_edge(clk) then
      if s_axis_tready = '1' then
        data <= s_axis_tdata;
        last <= s_axis_tlast;
        keep <= s_axis_tkeep when s_axis_tvalid = '1' else "0000";
      elsif m_axis_tready = '1' then
        data <= x"00" & data(31 downto 8);
        keep <= '0' & keep(3 downto 1);
      end if;
      if rst = '1' then
        keep <= "0000";
      end if;
    end if;
  end process;
  -- ]body
end architecture;
