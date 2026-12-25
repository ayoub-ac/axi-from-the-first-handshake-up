library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Exercise 17.6: watches a stream without touching it and says which
-- side has let the other one wait.
entity axis_watch is
  port (clk, rst    : in  std_logic;
        run         : in  std_logic;                      -- counts now
        axis_tvalid : in  std_logic;
        axis_tready : in  std_logic;
        clocks      : out unsigned(31 downto 0) := (others => '0');
        words       : out unsigned(31 downto 0) := (others => '0');
        no_receiver : out unsigned(31 downto 0) := (others => '0');
        no_sender   : out unsigned(31 downto 0) := (others => '0');
        longest     : out unsigned(31 downto 0) := (others => '0'));
end entity;

architecture rtl of axis_watch is
  signal pause : unsigned(31 downto 0) := (others => '0');
begin
  -- [body
  process (clk)
  begin
    if rising_edge(clk) then
      if run = '1' then
        clocks <= clocks + 1;
        pause  <= (others => '0');
        if axis_tvalid = '1' and axis_tready = '1' then
          words <= words + 1;
        elsif axis_tvalid = '1' then
          no_receiver <= no_receiver + 1;
          pause       <= pause + 1;
          if pause >= longest then
            longest <= pause + 1;           -- of one pause
          end if;
        else
          no_sender <= no_sender + 1;
        end if;
      end if;
      if rst = '1' then
        clocks      <= (others => '0');
        words       <= (others => '0');
        no_receiver <= (others => '0');
        no_sender   <= (others => '0');
        longest     <= (others => '0');
        pause       <= (others => '0');
      end if;
    end if;
  end process;
  -- ]body
end architecture;
