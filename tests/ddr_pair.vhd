library ieee;
use ieee.std_logic_1164.all;

-- Two chips and six wires between them; the data wires are SKEW ps
-- longer than the clock wire (or shorter: a negative number)
entity ddr_pair is
  generic (SKEW : integer := 0);
  port (clk, rst, far_clk : in  std_logic;
        s_axis_tdata      : in  std_logic_vector(7 downto 0);
        s_axis_tlast      : in  std_logic;
        s_axis_tvalid     : in  std_logic;
        s_axis_tready     : out std_logic;
        m_axis_tdata      : out std_logic_vector(7 downto 0);
        m_axis_tlast      : out std_logic;
        m_axis_tvalid     : out std_logic;
        m_axis_tready     : in  std_logic);
end entity;

architecture tb of ddr_pair is
  signal pclk, frame, pclk_f, frame_f : std_logic;
  signal d, d_f : std_logic_vector(3 downto 0);
begin
  near : entity work.ddr_tx
    port map (clk, rst, s_axis_tdata, s_axis_tlast, s_axis_tvalid,
              s_axis_tready, pclk, frame, d);
  pclk_f  <= transport pclk after 10 ns;
  frame_f <= transport frame after 10 ns + SKEW * 1 ps;
  d_f     <= transport d after 10 ns + SKEW * 1 ps;
  far : entity work.ddr_rx
    port map (pclk_f, frame_f, d_f, far_clk, rst, m_axis_tdata,
              m_axis_tlast, m_axis_tvalid, m_axis_tready);
end architecture;
