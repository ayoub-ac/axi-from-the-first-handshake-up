library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.net_pkg.all;

-- The recorder with a network: whoever sends a UDP packet that begins
-- with a 1 gets the samples; a 0 stops them.
entity recorder_net is
  generic (TEMP_EVERY : positive := 10_000_000;
           AW         : positive := 12);    -- room: 2**AW words of 32
  port (clk, rst      : in  std_logic;
        cs_n, sclk    : out std_logic;
        sdata         : in  std_logic_vector(1 downto 0);
        scl_i, sda_i  : in  std_logic;
        scl_low       : out std_logic;
        sda_low       : out std_logic;
        running       : out std_logic;
        losing        : out std_logic;                -- something is lost
        s_axis_tdata  : in  std_logic_vector(7 downto 0);     -- from the
        s_axis_tlast  : in  std_logic;                        -- MAC
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tdata  : out std_logic_vector(7 downto 0);     -- to the
        m_axis_tlast  : out std_logic;                        -- MAC
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic);
end entity;

architecture rtl of recorder_net is
  constant SIZE  : unsigned(10 downto 0) := to_unsigned(1040, 11);
  signal run     : std_logic := '0';
  signal client  : peer_t := NOBODY;
  signal sender  : peer_t;
  signal c_data  : std_logic_vector(7 downto 0);
  signal c_last, c_user, c_valid : std_logic;
  signal first   : std_logic := '1';
  signal r_data  : std_logic_vector(31 downto 0);
  signal r_keep  : std_logic_vector(3 downto 0);
  signal r_last, r_valid, r_ready : std_logic;
  signal b_data  : std_logic_vector(7 downto 0);
  signal b_last, b_valid, b_ready : std_logic;
  signal lost    : unsigned(15 downto 0);
begin
  running <= run;
  losing  <= '1' when lost /= 0 else '0';

  front : entity work.recorder
    generic map (AW => AW, TEMP_EVERY => TEMP_EVERY)
    port map (clk, rst, run, cs_n, sclk, sdata, scl_i, sda_i, scl_low,
              sda_low, r_data, r_keep, r_last, r_valid, r_ready, lost);
  bytes : entity work.axis_down
    port map (clk, rst, r_data, r_keep, r_last, r_valid, r_ready,
              b_data, b_last, b_valid, b_ready);
  net : entity work.net_udp
    port map (clk, rst, s_axis_tdata, s_axis_tlast, s_axis_tvalid,
              s_axis_tready, m_axis_tdata, m_axis_tlast, m_axis_tvalid,
              m_axis_tready, c_data, c_last, c_user, c_valid, sender,
              b_data, b_last, b_valid, b_ready, SIZE, client);

  -- [command
  process (clk)
  begin
    if rising_edge(clk) then
      if c_valid = '1' then
        first <= c_last;
        if first = '1' and unsigned(c_data) <= 1 then
          run <= c_data(0);
          if c_data(0) = '1' then
            client <= sender;
          end if;
        end if;
      end if;
      if rst = '1' then
        run   <= '0';
        first <= '1';
      end if;
    end if;
  end process;
  -- ]command
end architecture;
