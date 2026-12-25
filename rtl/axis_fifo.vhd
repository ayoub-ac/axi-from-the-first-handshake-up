library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- FIFO for packets. Normal: every word can leave at once. With PACKETS:
-- a packet leaves only when it is complete, and one that does not fit
-- or that carries an error disappears as a whole. DROP = false: the
-- sender waits for room instead; 2**AW words must hold a whole packet.
entity axis_fifo is
  generic (AW      : positive := 9;                       -- 2**AW words
           DW      : positive := 32;
           PACKETS : boolean  := false;
           DROP    : boolean  := true);
  port (clk, rst      : in  std_logic;
        s_axis_tdata  : in  std_logic_vector(DW - 1 downto 0);
        s_axis_tkeep  : in  std_logic_vector(DW / 8 - 1 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tuser  : in  std_logic;                    -- 1: error
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tdata  : out std_logic_vector(DW - 1 downto 0);
        m_axis_tkeep  : out std_logic_vector(DW / 8 - 1 downto 0);
        m_axis_tlast  : out std_logic;
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic;
        count         : out unsigned(AW downto 0);        -- words inside
        dropped       : out std_logic := '0');            -- one clock
end entity;

architecture rtl of axis_fifo is
  constant W : positive := DW + DW / 8 + 1;
  subtype word_t is std_logic_vector(W - 1 downto 0);
  type ram_t is array (0 to 2 ** AW - 1) of word_t;
  signal ram     : ram_t := (others => (others => '0'));
  signal wptr    : unsigned(AW downto 0) := (others => '0');
  signal safe    : unsigned(AW downto 0) := (others => '0');
  signal rptr    : unsigned(AW downto 0) := (others => '0');
  signal rnext   : unsigned(AW downto 0);
  signal q       : word_t := (others => '0');
  signal q_valid : std_logic := '0';
  signal full    : std_logic;
  signal losing  : std_logic := '0';
begin
  count         <= wptr - rptr;
  full          <= '1' when wptr - rptr = 2 ** AW else '0';
  s_axis_tready <= '1' when PACKETS and DROP else not full;
  rnext         <= rptr + 1 when (q_valid and m_axis_tready) = '1'
                   else rptr;
  m_axis_tvalid <= q_valid;
  (m_axis_tlast, m_axis_tkeep, m_axis_tdata) <= q;

  -- [write
  process (clk)
    variable lost : std_logic;
  begin
    if rising_edge(clk) then
      dropped <= '0';
      if s_axis_tvalid = '1' and s_axis_tready = '1' then
        lost := losing or full;
        if lost = '0' then
          ram(to_integer(wptr(AW - 1 downto 0)))
            <= s_axis_tlast & s_axis_tkeep & s_axis_tdata;
          wptr <= wptr + 1;
        end if;
        losing <= lost;
        if not PACKETS then
          safe <= wptr + 1;
        elsif s_axis_tlast = '1' then
          losing <= '0';
          if lost = '1' or s_axis_tuser = '1' then
            wptr    <= safe;                      -- as if it never came
            dropped <= '1';
          else
            safe <= wptr + 1;                     -- now it may leave
          end if;
        end if;
      end if;
      if rst = '1' then
        wptr   <= (others => '0');
        safe   <= (others => '0');
        losing <= '0';
      end if;
    end if;
  end process;
  -- ]write

  -- [read
  process (clk)
  begin
    if rising_edge(clk) then
      q       <= ram(to_integer(rnext(AW - 1 downto 0)));
      rptr    <= rnext;
      q_valid <= '1' when rnext /= safe else '0';
      if rst = '1' then
        rptr    <= (others => '0');
        q_valid <= '0';
      end if;
    end if;
  end process;
  -- ]read
end architecture;
