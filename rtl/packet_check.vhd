library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Watches the packets of the recorder: length and number (Exercise 2.6)
entity packet_check is
  generic (WORDS : positive := 260);
  port (clk, rst     : in  std_logic;
        axis_tdata   : in  std_logic_vector(31 downto 0);
        axis_tlast   : in  std_logic;
        axis_tvalid  : in  std_logic;
        axis_tready  : in  std_logic;
        wrong_length : out std_logic := '0';               -- one clock
        wrong_number : out std_logic := '0');              -- one clock
end entity;

architecture rtl of packet_check is
  signal count    : natural range 0 to WORDS := 0;
  signal expected : unsigned(31 downto 0) := (others => '0');
  signal known    : std_logic := '0';
begin
  process (clk)
  begin
    if rising_edge(clk) then
      -- [body
      wrong_length <= '0';
      wrong_number <= '0';
      if axis_tvalid = '1' and axis_tready = '1' then
        if count = 0 then                         -- the number
          if known = '1' and unsigned(axis_tdata) /= expected then
            wrong_number <= '1';
          end if;
          expected <= unsigned(axis_tdata) + 1;
          known    <= '1';
        end if;
        if count /= WORDS then                    -- WORDS: too long
          count <= count + 1;
        end if;
        if axis_tlast = '1' then
          count <= 0;
          if count /= WORDS - 1 then
            wrong_length <= '1';
          end if;
        end if;
      end if;
      -- ]body
      if rst = '1' then
        count <= 0;
        known <= '0';
      end if;
    end if;
  end process;
end architecture;
