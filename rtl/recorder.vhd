library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- The first half of the recorder, the same on both boards: converters
-- and thermometer in, packets out
entity recorder is
  generic (AW         : positive := 12;           -- 2**AW words of 32
           TEMP_EVERY : positive := 10_000_000);              -- 100 ms
  port (clk, rst      : in  std_logic;
        run           : in  std_logic;
        cs_n, sclk    : out std_logic;
        sdata         : in  std_logic_vector(1 downto 0);
        scl_i, sda_i  : in  std_logic;
        scl_low       : out std_logic;
        sda_low       : out std_logic;
        m_axis_tdata  : out std_logic_vector(31 downto 0);
        m_axis_tkeep  : out std_logic_vector(3 downto 0);
        m_axis_tlast  : out std_logic;
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic;
        lost          : out unsigned(15 downto 0));       -- packets
end entity;

architecture rtl of recorder is
  constant NO_SENSOR : signed(11 downto 0) := x"800";     -- -128 degrees
  signal adc_on, valid, t_go, t_valid, t_failed, drop : std_logic;
  signal sample      : std_logic_vector(31 downto 0);
  signal t_value     : signed(11 downto 0);
  signal temperature : signed(11 downto 0) := NO_SENSOR;
  signal pause       : natural range 0 to TEMP_EVERY - 1 := 0;
  signal p_data      : std_logic_vector(31 downto 0);
  signal p_last, p_valid : std_logic;
  signal lost_r      : unsigned(15 downto 0) := (others => '0');
begin
  -- [parts
  converters : entity work.spi_adc
    generic map (N => 2, PERIOD => 100, LATE => 1)
    port map (clk, rst, adc_on, cs_n, sclk, sdata, sample, valid);
  thermometer : entity work.tmp102
    port map (clk, rst, t_go, t_value, t_valid, t_failed,
              scl_i, scl_low, sda_i, sda_low);
  pack : entity work.packer
    port map (clk, rst, run, adc_on, sample, valid, temperature, lost_r,
              p_data, p_last, p_valid);
  -- nothing before this point can wait, everything after it may
  store : entity work.axis_fifo
    generic map (AW => AW, DW => 32, PACKETS => true)
    port map (clk, rst, p_data, "1111", p_last, '0', p_valid, open,
              m_axis_tdata, m_axis_tkeep, m_axis_tlast, m_axis_tvalid,
              m_axis_tready, open, drop);
  -- ]parts

  lost <= lost_r;
  t_go <= '1' when pause = TEMP_EVERY - 1 else '0';
  process (clk)
  begin
    if rising_edge(clk) then
      pause <= pause + 1 when pause /= TEMP_EVERY - 1 else 0;
      if t_valid = '1' then
        temperature <= t_value;
      elsif t_failed = '1' then
        temperature <= NO_SENSOR;
      end if;
      if drop = '1' then
        lost_r <= lost_r + 1;
      end if;
      if rst = '1' then
        lost_r <= (others => '0');
        pause  <= 0;
      end if;
    end if;
  end process;
end architecture;
