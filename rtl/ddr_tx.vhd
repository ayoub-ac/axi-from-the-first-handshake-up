library ieee;
use ieee.std_logic_1164.all;

-- Sends packets to another chip over six wires: four bits at each edge
-- of pclk, and frame = '1' from the first to the last byte. With clk =
-- 100 MHz: pclk = 50 MHz, 50 MB/s. A packet must come without pauses.
entity ddr_tx is
  port (clk, rst      : in  std_logic;
        s_axis_tdata  : in  std_logic_vector(7 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        pclk          : out std_logic := '0';
        frame         : out std_logic := '0';
        d             : out std_logic_vector(3 downto 0) := x"0");
end entity;

architecture rtl of ddr_tx is
  signal half  : std_logic := '0';                 -- first half is out
  signal gap   : std_logic := '0';                 -- one byte of pause
  signal upper : std_logic_vector(3 downto 0) := x"0";
begin
  -- [body
  s_axis_tready <= not half and not gap;

  process (clk)
  begin
    if rising_edge(clk) then
      half <= not half;
      if half = '1' then
        d <= upper;
      else
        frame <= s_axis_tvalid and s_axis_tready;
        gap   <= s_axis_tvalid and s_axis_tready and s_axis_tlast;
        d     <= s_axis_tdata(3 downto 0);
        upper <= s_axis_tdata(7 downto 4);
      end if;
      if rst = '1' then
        frame <= '0';
        gap   <= '0';
      end if;
    end if;
    if falling_edge(clk) then
      pclk <= half;                       -- in the middle of the bits
    end if;
  end process;
  -- ]body
end architecture;
