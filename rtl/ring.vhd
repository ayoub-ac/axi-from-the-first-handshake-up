library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.axi_pkg.all;

-- Goes through a ring of descriptors and gives each one to an engine.
-- A descriptor has four words: address, size, state, free for the
-- program. state(31) = 1: it belongs to the hardware.
entity ring is
  port (clk, rst : in  std_logic;
        on_i     : in  std_logic;
        base     : in  unsigned(31 downto 0);
        count    : in  unsigned(15 downto 0);             -- descriptors
        kick     : in  std_logic;                         -- look again
        index    : out unsigned(15 downto 0);
        hungry   : out std_logic;              -- waits for a descriptor
        finished : out std_logic := '0';                  -- one clock
        bad      : out std_logic := '0';                  -- one clock
        -- the engine
        start    : out std_logic := '0';
        address  : out unsigned(31 downto 0) := (others => '0');
        size     : out unsigned(23 downto 0) := (others => '0');
        done     : in  std_logic;
        result   : in  std_logic_vector(30 downto 0);
        -- its own way to the memory
        ar       : out ax_t;
        arrdy    : in  std_logic;
        r        : in  r_t;
        aw       : out ax_t;
        awrdy    : in  std_logic;
        w        : out w_t;
        wrdy     : in  std_logic;
        b        : in  b_t);
end entity;

architecture rtl of ring is
  type state_t is (OFF, ASK, GET, WAITING, RUN, TELL, ANSWER);
  signal state : state_t := OFF;
  signal aw_open, w_open : std_logic := '0';       -- not yet taken
  signal n     : unsigned(15 downto 0) := (others => '0');
  signal word  : unsigned(1 downto 0) := "00";
  signal here  : unsigned(31 downto 0);
  signal again : std_logic := '0';
  signal keep  : std_logic_vector(30 downto 0) := (others => '0');
begin
  index  <= n;
  hungry <= '1' when state = WAITING else '0';
  here   <= base + shift_left(resize(n, 32), 4);

  -- [bus
  process (all)
  begin
    ar       <= AX_NONE;
    ar.addr  <= std_logic_vector(here);
    ar.len   <= x"02";                              -- three words
    ar.size  <= "010";
    ar.valid <= '1' when state = ASK else '0';
    aw       <= AX_NONE;
    aw.addr  <= std_logic_vector(here + 8);         -- only the state
    aw.size  <= "010";
    aw.valid <= aw_open;
    w        <= (data => '0' & keep, strb => "1111", last => '1',
                 valid => '0');
    w.valid  <= w_open;
  end process;
  -- ]bus

  -- [steps
  process (clk)
  begin
    if rising_edge(clk) then
      start    <= '0';
      finished <= '0';
      bad      <= '0';
      again    <= again or kick;
      case state is
        when OFF =>
          n <= (others => '0');
          if on_i = '1' then
            state <= ASK;
          end if;
        -- [look
        when ASK =>
          again <= kick;
          word  <= "00";
          if arrdy = '1' then
            state <= GET;
          end if;
        when GET =>
          if r.valid = '1' then
            word <= word + 1;
            if word = 0 then
              address <= unsigned(r.data);
            elsif word = 1 then
              size <= unsigned(r.data(23 downto 0));
            end if;
            if r.last = '1' then
              if r.data(31) = '1' and r.resp = "00" then
                start <= '1';
                state <= RUN;
              else
                bad   <= r.resp(1);
                state <= WAITING;
              end if;
            end if;
          end if;
        when WAITING =>                        -- the program is behind
          if on_i = '0' then
            state <= OFF;
          elsif again = '1' then
            state <= ASK;
          end if;
        -- ]look
        when RUN =>
          if done = '1' then
            keep    <= result;
            state   <= TELL;
            aw_open <= '1';                    -- both at the same time
            w_open  <= '1';
          end if;
        when TELL =>
          if awrdy = '1' then
            aw_open <= '0';
          end if;
          if wrdy = '1' then
            w_open <= '0';
          end if;
          if (aw_open = '0' or awrdy = '1')
             and (w_open = '0' or wrdy = '1') then
            state <= ANSWER;
          end if;
        when ANSWER =>
          if b.valid = '1' then
            finished <= '1';                   -- now the program may look
            bad      <= b.resp(1);
            n        <= n + 1;
            if n + 1 >= count then
              n <= (others => '0');
            end if;
            state <= ASK when on_i = '1' else OFF;
          end if;
      end case;
      if rst = '1' then
        state   <= OFF;
        aw_open <= '0';
        w_open  <= '0';
        again   <= '0';
      end if;
    end if;
  end process;
  -- ]steps
end architecture;
