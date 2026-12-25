library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.axi_pkg.all;

-- The ring of Chapter 14 with one descriptor in reserve: while the
-- engine works, the next job is read, and it begins at once.
entity ring_ahead is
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

architecture rtl of ring_ahead is
  type state_t is (OFF, ASK, GET, WAITING, RUN, TELL, ANSWER);
  signal state : state_t := OFF;
  signal aw_open, w_open : std_logic := '0';       -- not yet taken
  signal n     : unsigned(15 downto 0) := (others => '0');   -- in work
  signal next_n : unsigned(15 downto 0);
  signal word  : unsigned(1 downto 0) := "00";
  signal ahead : std_logic := '0';             -- we read the one after n
  signal have  : std_logic := '0';             -- it is ours
  signal busy  : std_logic := '0';             -- the engine works
  signal ended : std_logic := '0';
  signal again : std_logic := '0';
  signal next_address : unsigned(31 downto 0) := (others => '0');
  signal next_size    : unsigned(23 downto 0) := (others => '0');
  signal keep  : std_logic_vector(30 downto 0) := (others => '0');

  function place(b : unsigned; k : unsigned) return unsigned is
  begin
    return b + shift_left(resize(k, 32), 4);
  end function;
begin
  index  <= n;
  hungry <= '1' when state = WAITING else '0';
  next_n <= n + 1 when n + 1 < count else (others => '0');

  -- [bus
  process (all)
  begin
    ar       <= AX_NONE;
    ar.addr  <= std_logic_vector(place(base, n)) when ahead = '0'
                else std_logic_vector(place(base, next_n));
    ar.len   <= x"02";                              -- three words
    ar.size  <= "010";
    ar.valid <= '1' when state = ASK else '0';
    aw       <= AX_NONE;
    aw.addr  <= std_logic_vector(place(base, n) + 8);
    aw.size  <= "010";
    aw.valid <= aw_open;
    w        <= (data => '0' & keep, strb => "1111", last => '1',
                 valid => '0');
    w.valid  <= w_open;
  end process;
  -- ]bus

  -- [steps
  process (clk)
    variable ours : std_logic;
  begin
    if rising_edge(clk) then
      start    <= '0';
      finished <= '0';
      bad      <= '0';
      again    <= again or kick;
      ended    <= ended or done;
      if done = '1' then
        keep <= result;
      end if;
      case state is
        when OFF =>
          n     <= (others => '0');
          busy  <= '0';
          have  <= '0';
          ahead <= '0';
          if on_i = '1' then
            state <= ASK;
          end if;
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
              next_address <= unsigned(r.data);
            elsif word = 1 then
              next_size <= unsigned(r.data(23 downto 0));
            end if;
            if r.last = '1' then
              ours := r.data(31) and not r.resp(1);
              bad  <= r.resp(1);
              if ahead = '1' then              -- in reserve
                have  <= ours;
                state <= RUN;
              elsif ours = '1' then            -- the engine waits for it
                start   <= '1';
                address <= next_address;
                size    <= next_size;
                busy    <= '1';
                ahead   <= '1';
                state   <= ASK when count /= 1 else RUN;
              else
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
        -- [reserve
        when RUN =>
          if ended = '1' then
            ended <= done;
            busy  <= have;
            if have = '1' then                 -- without a pause
              start   <= '1';
              address <= next_address;
              size    <= next_size;
            end if;
            have    <= '0';
            state   <= TELL;
            aw_open <= '1';                    -- both at the same time
            w_open  <= '1';
          end if;
        -- ]reserve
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
            n        <= next_n;
            ahead    <= busy;
            state    <= ASK when on_i = '1' else
                        RUN when busy = '1' else OFF;
          end if;
      end case;
      if rst = '1' then
        state   <= OFF;
        aw_open <= '0';
        w_open  <= '0';
        again   <= '0';
        ended   <= '0';
      end if;
    end if;
  end process;
  -- ]steps
end architecture;
