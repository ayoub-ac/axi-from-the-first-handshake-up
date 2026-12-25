library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Fills a part of the memory with 0, 1, 2, ...: one master, only writes
entity bug12 is
  port (clk, rst : in  std_logic;
        start    : in  std_logic;
        address  : in  unsigned(15 downto 0);             -- whole words
        words    : in  unsigned(11 downto 0);
        done     : out std_logic := '0';                  -- one clock
        awaddr   : out unsigned(15 downto 0) := (others => '0');
        awlen    : out unsigned(7 downto 0) := (others => '0');
        awvalid  : out std_logic := '0';
        awready  : in  std_logic;
        wdata    : out unsigned(31 downto 0) := (others => '0');
        wlast    : out std_logic;
        wvalid   : out std_logic := '0';
        wready   : in  std_logic;
        bvalid   : in  std_logic);                        -- always taken
end entity;

architecture rtl of bug12 is
  type state_t is (IDLE, CUT, SEND, ANSWERS);
  signal state : state_t := IDLE;
  signal at    : unsigned(15 downto 0) := (others => '0');
  signal left  : unsigned(11 downto 0) := (others => '0');
  signal beats : unsigned(11 downto 0) := (others => '0');   -- to come
  signal open_n : unsigned(7 downto 0) := (others => '0');   -- no answer
begin
  wlast <= '1' when beats = 1 else '0';

  process (clk)
    variable n : unsigned(11 downto 0);
  begin
    if rising_edge(clk) then
      done <= '0';
      -- [answers
      if awvalid = '1' and awready = '1' and bvalid = '0' then
        open_n <= open_n + 1;
      elsif not (awvalid = '1' and awready = '1') and bvalid = '1' then
        open_n <= open_n - 1;
      end if;
      -- ]answers
      case state is
        when IDLE =>
          if start = '1' then
            at    <= address;
            left  <= words;
            wdata <= (others => '0');
            state <= CUT;
          end if;
        -- [cut
        when CUT =>                        -- how long is the next burst?
          n := to_unsigned(16, 12);
          if left < n then
            n := left;
          end if;
          if 1024 - resize(at(11 downto 2), 12) < n then  -- 4 KB
            n := 1024 - resize(at(11 downto 2), 12);
          end if;
          awaddr  <= at;
          awlen   <= resize(n - 1, 8);
          awvalid <= '1';
          wvalid  <= '1';                                      --! good
          beats   <= n;
          at      <= at + shift_left(resize(n, 16), 2);
          left    <= left - n;
          state   <= SEND;
        -- ]cut
        -- [send
        when SEND =>
          if awvalid = '1' and awready = '1' then              --! bad
            awvalid <= '0';                                    --! bad
            wvalid  <= '1';                  -- now the data   --! bad
          end if;                                              --! bad
          if awready = '1' then                                --! good
            awvalid <= '0';                                    --! good
          end if;                                              --! good
          if wvalid = '1' and wready = '1' then
            wdata <= wdata + 1;
            beats <= beats - 1;
            if beats = 1 then
              wvalid <= '0';
            end if;
          end if;
          if awvalid = '0' and wvalid = '0' and beats = 0 then --! bad
          if awvalid = '0' and wvalid = '0' then               --! good
            state <= CUT when left /= 0 else ANSWERS;
          end if;
        when ANSWERS =>
          if open_n = 0 then
            done  <= '1';
            state <= IDLE;
          end if;
        -- ]send
      end case;
    end if;
  end process;
end architecture;
