library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Makes packets: four words of header and SAMPLES words of samples. The
-- converter does not wait, so there is no tready: every word is taken.
entity packer is
  generic (SAMPLES : positive := 256);
  port (clk, rst      : in  std_logic;
        run           : in  std_logic;
        adc_on        : out std_logic;             -- a packet ends whole
        sample        : in  std_logic_vector(31 downto 0);
        valid         : in  std_logic;             -- one clock
        temperature   : in  signed(11 downto 0);
        lost          : in  unsigned(15 downto 0);
        m_axis_tdata  : out std_logic_vector(31 downto 0)
                            := (others => '0');
        m_axis_tlast  : out std_logic := '0';
        m_axis_tvalid : out std_logic := '0');
end entity;

architecture rtl of packer is
  signal clocks : unsigned(63 downto 0) := (others => '0');
  signal moment : unsigned(63 downto 0) := (others => '0');
  signal number : unsigned(31 downto 0) := (others => '0');
  signal count  : natural range 0 to SAMPLES - 1 := 0;
  signal step   : natural range 0 to 5 := 5;               -- 5: nothing
  signal hold   : std_logic_vector(31 downto 0) := (others => '0');
begin
  adc_on <= '1' when run = '1' or count /= 0 else '0';

  process (clk)
  begin
    if rising_edge(clk) then
      clocks        <= clocks + 1;
      m_axis_tvalid <= '0';
      m_axis_tlast  <= '0';
      -- [words
      if valid = '1' then
        hold <= sample;
        step <= 0 when count = 0 else 4;
        if count = 0 then
          moment <= clocks;                    -- of the first sample
        end if;
      elsif step /= 5 then
        m_axis_tvalid <= '1';
        step          <= step + 1;
        case step is
          when 0 => m_axis_tdata <= std_logic_vector(number);
          when 1 => m_axis_tdata <= std_logic_vector(lost)
                      & std_logic_vector(resize(temperature, 16));
          when 2 =>
            m_axis_tdata <= std_logic_vector(moment(31 downto 0));
          when 3 =>
            m_axis_tdata <= std_logic_vector(moment(63 downto 32));
          when others =>
            m_axis_tdata <= hold;
            count        <= count + 1 when count /= SAMPLES - 1 else 0;
            if count = SAMPLES - 1 then
              m_axis_tlast <= '1';
              number       <= number + 1;
            end if;
        end case;
      end if;
      -- ]words
      if rst = '1' then
        clocks <= (others => '0');
        number <= (others => '0');
        count  <= 0;
        step   <= 5;
      end if;
    end if;
  end process;
end architecture;
