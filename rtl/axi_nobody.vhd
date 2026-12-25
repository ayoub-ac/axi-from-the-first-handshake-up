library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.axi_pkg.all;

-- The slave for all addresses without an owner: it takes everything and
-- answers with DECERR, with the right number of beats. (Exercise 11.6)
entity axi_nobody is
  port (clk, rst : in  std_logic;
        aw       : in  ax_t;
        awready  : out std_logic;
        w        : in  w_t;
        wready   : out std_logic;
        b        : out b_t;
        bready   : in  std_logic;
        ar       : in  ax_t;
        arready  : out std_logic;
        r        : out r_t;
        rready   : in  std_logic);
end entity;

architecture rtl of axi_nobody is
  type step_t is (IDLE, SWALLOW, ANSWER);
  signal step    : step_t := IDLE;
  signal wid     : std_logic_vector(3 downto 0) := x"0";
  signal rid     : std_logic_vector(3 downto 0) := x"0";
  signal reading : std_logic := '0';
  signal left    : unsigned(7 downto 0) := x"00";         -- beats
begin
  -- [body
  awready <= '1' when step = IDLE else '0';
  wready  <= '1' when step = SWALLOW else '0';
  b.id    <= wid;
  b.resp  <= "11";
  b.valid <= '1' when step = ANSWER else '0';
  arready <= not reading;
  r.id    <= rid;
  r.data  <= (others => '0');
  r.resp  <= "11";
  r.last  <= '1' when left = 0 else '0';
  r.valid <= reading;

  process (clk)
  begin
    if rising_edge(clk) then
      case step is
        when IDLE =>
          if aw.valid = '1' then
            wid  <= aw.id;
            step <= SWALLOW;
          end if;
        when SWALLOW =>
          if w.valid = '1' and w.last = '1' then
            step <= ANSWER;
          end if;
        when ANSWER =>
          if bready = '1' then
            step <= IDLE;
          end if;
      end case;
      if reading = '0' then
        reading <= ar.valid;
        rid     <= ar.id;
        left    <= unsigned(ar.len);
      elsif rready = '1' then
        left <= left - 1;
        if left = 0 then
          reading <= '0';
        end if;
      end if;
      if rst = '1' then
        step    <= IDLE;
        reading <= '0';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
