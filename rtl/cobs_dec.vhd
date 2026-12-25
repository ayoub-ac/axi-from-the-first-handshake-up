library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.crc_pkg.all;

-- The way back: finds the packets in a serial stream and checks them.
-- The last byte carries tuser = 1 if the CRC or the format is wrong.
entity cobs_dec is
  port (clk, rst      : in  std_logic;
        s_axis_tdata  : in  std_logic_vector(7 downto 0);
        s_axis_tvalid : in  std_logic;                    -- always taken
        m_axis_tdata  : out std_logic_vector(7 downto 0)
                            := (others => '0');
        m_axis_tlast  : out std_logic := '0';
        m_axis_tuser  : out std_logic := '0';
        m_axis_tvalid : out std_logic := '0');            -- one clock
end entity;

architecture rtl of cobs_dec is
  type line_t is array (0 to 2) of std_logic_vector(7 downto 0);
  signal left  : unsigned(7 downto 0) := x"00";     -- bytes until a code
  signal full  : std_logic := '1';                  -- the code was 255
  signal wait3 : line_t := (others => x"00");       -- the CRC is behind
  signal have  : natural range 0 to 3 := 0;
  signal crc   : std_logic_vector(15 downto 0) := x"FFFF";
begin
  -- [body
  process (clk)
    variable new_b : boolean;
    variable b     : std_logic_vector(7 downto 0);
  begin
    if rising_edge(clk) then
      m_axis_tvalid <= '0';
      new_b := false;
      b     := s_axis_tdata;
      -- [bytes
      if s_axis_tvalid = '1' then
        if s_axis_tdata = x"00" then                 -- the end
          m_axis_tdata  <= wait3(2);
          m_axis_tlast  <= '1';
          m_axis_tuser  <= '0' when left = 0 and crc = x"F0B8" else '1';
          m_axis_tvalid <= '1' when have = 3 else '0';
          left <= x"00";
          full <= '1';
          have <= 0;
          crc  <= x"FFFF";
        elsif left = 0 then                          -- a code
          left  <= unsigned(s_axis_tdata) - 1;
          full  <= '1' when s_axis_tdata = x"FF" else '0';
          new_b := full = '0';
          b     := x"00";
        else
          left  <= left - 1;
          new_b := true;
        end if;
      end if;
      -- ]bytes
      if new_b then
        crc   <= crc16(crc, b);
        wait3 <= b & wait3(0 to 1);
        if have = 3 then
          m_axis_tdata  <= wait3(2);
          m_axis_tlast  <= '0';
          m_axis_tuser  <= '0';
          m_axis_tvalid <= '1';
        else
          have <= have + 1;
        end if;
      end if;
      if rst = '1' then
        left <= x"00";
        full <= '1';
        have <= 0;
        crc  <= x"FFFF";
      end if;
    end if;
  end process;
  -- ]body
end architecture;
