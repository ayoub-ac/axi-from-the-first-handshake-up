library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Watches the read channels of a bus without touching them and counts
-- where the clocks go.
entity axi_monitor is
  port (clk, rst      : in  std_logic;
        run           : in  std_logic;                    -- counts now
        axi_arvalid   : in  std_logic;
        axi_arready   : in  std_logic;
        axi_rvalid    : in  std_logic;
        axi_rready    : in  std_logic;
        axi_rlast     : in  std_logic;
        clocks        : out unsigned(31 downto 0) := (others => '0');
        beats         : out unsigned(31 downto 0) := (others => '0');
        no_data       : out unsigned(31 downto 0) := (others => '0');
        no_room       : out unsigned(31 downto 0) := (others => '0');
        nothing       : out unsigned(31 downto 0) := (others => '0');
        bursts        : out unsigned(31 downto 0) := (others => '0');
        latency_sum   : out unsigned(31 downto 0) := (others => '0');
        latency_max   : out unsigned(15 downto 0) := (others => '0'));
end entity;

architecture rtl of axi_monitor is
  type times_t is array (0 to 15) of unsigned(15 downto 0);
  signal asked_at : times_t := (others => (others => '0'));
  signal now_v    : unsigned(15 downto 0) := (others => '0');
  signal head, tail : unsigned(4 downto 0) := (others => '0');
  signal first    : std_logic := '1';               -- of a burst
begin
  -- [body
  process (clk)
    variable wait_n : unsigned(15 downto 0);
  begin
    if rising_edge(clk) then
      now_v <= now_v + 1;
      if axi_arvalid = '1' and axi_arready = '1' then
        asked_at(to_integer(head(3 downto 0))) <= now_v;
        head <= head + 1;
      end if;
      if axi_rvalid = '1' and axi_rready = '1' then
        first <= axi_rlast;
        if first = '1' then
          wait_n := now_v - asked_at(to_integer(tail(3 downto 0)));
          tail   <= tail + 1;
          if run = '1' then
            bursts      <= bursts + 1;
            latency_sum <= latency_sum + wait_n;
            if wait_n > latency_max then
              latency_max <= wait_n;
            end if;
          end if;
        end if;
      end if;
      -- [drawers
      if run = '1' then
        clocks <= clocks + 1;
        if axi_rvalid = '1' and axi_rready = '1' then
          beats <= beats + 1;                     -- a word has moved
        elsif axi_rvalid = '1' then
          no_room <= no_room + 1;                 -- the master is slow
        elsif head /= tail or first = '0' then
          no_data <= no_data + 1;                 -- the memory is slow
        else
          nothing <= nothing + 1;                 -- nobody has asked
        end if;
      end if;
      -- ]drawers
      if rst = '1' then
        clocks      <= (others => '0');
        beats       <= (others => '0');
        no_data     <= (others => '0');
        no_room     <= (others => '0');
        nothing     <= (others => '0');
        bursts      <= (others => '0');
        latency_sum <= (others => '0');
        latency_max <= (others => '0');
      end if;
    end if;
  end process;
  -- ]body
end architecture;
