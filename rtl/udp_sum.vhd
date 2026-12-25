library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.net_pkg.all;

-- The checksum of a UDP packet while its payload goes by. first_sum is
-- the sum of the pseudo header and the UDP header.
entity udp_sum is
  port (clk, rst  : in  std_logic;
        first_sum : in  unsigned(15 downto 0);
        tdata     : in  std_logic_vector(7 downto 0);
        tlast     : in  std_logic;
        moved     : in  std_logic;             -- tvalid and tready
        checksum  : out std_logic_vector(15 downto 0) := x"0000";
        valid     : out std_logic := '0');             -- one clock
end entity;

architecture rtl of udp_sum is
  signal sum   : unsigned(15 downto 0) := (others => '0');
  signal upper : std_logic := '1';             -- the next byte is left
  signal first : std_logic := '1';
begin
  -- [body
  process (clk)
    variable s, w : unsigned(15 downto 0);
  begin
    if rising_edge(clk) then
      valid <= '0';
      if moved = '1' then
        s := first_sum when first = '1' else sum;
        w := unsigned(tdata) & x"00" when upper = '1'
             else x"00" & unsigned(tdata);
        s     := add1(s, w);
        sum   <= s;
        upper <= not upper;
        first <= '0';
        if tlast = '1' then
          -- 0 would mean "no checksum", so it is sent as FFFF
          checksum <= x"FFFF" when s = x"FFFF"
                      else not std_logic_vector(s);
          valid    <= '1';
          upper    <= '1';
          first    <= '1';
        end if;
      end if;
      if rst = '1' then
        upper <= '1';
        first <= '1';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
