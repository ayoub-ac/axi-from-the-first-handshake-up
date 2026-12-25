library ieee;
use ieee.std_logic_1164.all;

-- A packet for a serial line with escape bytes, RFC 1055
-- (Exercise 20.6)
entity slip_enc is
  port (clk, rst      : in  std_logic;
        s_axis_tdata  : in  std_logic_vector(7 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tdata  : out std_logic_vector(7 downto 0);
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic);
end entity;

architecture rtl of slip_enc is
  type state_t is (FIRST, SECOND, ENDING);
  signal state  : state_t := FIRST;
  signal escape : std_logic;
begin
  -- [body
  escape <= '1' when s_axis_tdata = x"C0" or s_axis_tdata = x"DB"
            else '0';

  m_axis_tvalid <= s_axis_tvalid when state = FIRST else '1';
  m_axis_tdata  <= x"C0" when state = ENDING
                   else x"DC" when state = SECOND and s_axis_tdata = x"C0"
                   else x"DD" when state = SECOND
                   else x"DB" when escape = '1'
                   else s_axis_tdata;
  -- a byte is done when its last piece moves
  s_axis_tready <= m_axis_tready when state = SECOND
                   or (state = FIRST and escape = '0') else '0';

  process (clk)
  begin
    if rising_edge(clk) then
      if m_axis_tvalid = '1' and m_axis_tready = '1' then
        if state = FIRST and escape = '1' then
          state <= SECOND;
        elsif state /= ENDING and s_axis_tlast = '1' then
          state <= ENDING;
        else
          state <= FIRST;
        end if;
      end if;
      if rst = '1' then
        state <= FIRST;
      end if;
    end if;
  end process;
  -- ]body
end architecture;
