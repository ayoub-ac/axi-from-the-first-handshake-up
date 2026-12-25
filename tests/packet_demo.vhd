library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- The packer with a FIFO behind it, for the figures of Chapters 2 and 3
entity packet_demo is
  generic (SAMPLES : positive := 3; AW : positive := 4);
  port (clk, rst      : in  std_logic;
        run           : in  std_logic;
        adc_on        : out std_logic;
        sample        : in  std_logic_vector(31 downto 0);
        valid         : in  std_logic;
        temperature   : in  signed(11 downto 0);
        p_tdata       : out std_logic_vector(31 downto 0);
        p_tlast       : out std_logic;
        p_tvalid      : out std_logic;
        m_axis_tdata  : out std_logic_vector(31 downto 0);
        m_axis_tkeep  : out std_logic_vector(3 downto 0);
        m_axis_tlast  : out std_logic;
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic;
        count         : out unsigned(AW downto 0);
        dropped       : out std_logic);
end entity;

architecture tb of packet_demo is
begin
  pack : entity work.packer
    generic map (SAMPLES => SAMPLES)
    port map (clk, rst, run, adc_on, sample, valid, temperature, x"0000",
              p_tdata, p_tlast, p_tvalid);
  store : entity work.axis_fifo
    generic map (AW => AW, DW => 32, PACKETS => true)
    port map (clk, rst, p_tdata, "1111", p_tlast, '0', p_tvalid, open,
              m_axis_tdata, m_axis_tkeep, m_axis_tlast, m_axis_tvalid,
              m_axis_tready, count, dropped);
end architecture;
