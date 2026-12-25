library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Memory to stream. A burst is requested only when an empty box waits
-- for its words, so rready can be 1 all the time.
entity axi_read is
  generic (DW    : positive := 32;                        -- 32 or 64
           BEATS : positive := 16;                        -- 2, 4, 8, 16
           BOXES : positive := 4;                         -- 1, 2, 4, 8
           ID    : natural  := 0);                        -- 0 to 3
  port (clk, rst      : in  std_logic;
        start         : in  std_logic;                    -- one clock
        address       : in  unsigned(31 downto 0);        -- whole words
        size          : in  unsigned(23 downto 0);        -- in bytes
        busy          : out std_logic := '0';
        done          : out std_logic := '0';             -- one clock
        failed        : out std_logic := '0';
        m_axis_tdata  : out std_logic_vector(DW - 1 downto 0);
        m_axis_tkeep  : out std_logic_vector(DW / 8 - 1 downto 0);
        m_axis_tlast  : out std_logic := '0';
        m_axis_tvalid : out std_logic := '0';
        m_axis_tready : in  std_logic;
        m_axi_arid    : out std_logic_vector(1 downto 0);
        m_axi_araddr  : out std_logic_vector(31 downto 0);
        m_axi_arlen   : out std_logic_vector(7 downto 0);
        m_axi_arsize  : out std_logic_vector(2 downto 0);
        m_axi_arburst : out std_logic_vector(1 downto 0);
        m_axi_arvalid : out std_logic;
        m_axi_arready : in  std_logic;
        m_axi_rid     : in  std_logic_vector(1 downto 0);
        m_axi_rdata   : in  std_logic_vector(DW - 1 downto 0);
        m_axi_rresp   : in  std_logic_vector(1 downto 0);
        m_axi_rlast   : in  std_logic;
        m_axi_rvalid  : in  std_logic;
        m_axi_rready  : out std_logic);
end entity;

architecture rtl of axi_read is
  function log2(n : positive) return natural is
  begin
    for i in 0 to 10 loop
      if 2 ** i = n then
        return i;
      end if;
    end loop;
    return 0;
  end function;
  constant LOW  : natural  := log2(DW / 8);
  constant BB   : natural  := log2(BEATS);
  constant ROOM : positive := BOXES * BEATS;              -- in words
  constant PW   : positive := log2(ROOM) + 1;

  type ram_t is array (0 to ROOM - 1) of
    std_logic_vector(DW - 1 downto 0);
  signal ram    : ram_t := (others => (others => '0'));
  signal at     : unsigned(31 downto 0) := (others => '0');
  signal ask    : unsigned(24 - LOW downto 0) := (others => '0');
  signal out_n  : unsigned(24 - LOW downto 0) := (others => '0');
  signal tail_n : unsigned(LOW - 1 downto 0) := (others => '0');
  signal n      : unsigned(BB downto 0);                  -- this burst
  signal go     : std_logic;
  -- words that are promised, that have come, and that have left
  signal promised, come, gone : unsigned(PW - 1 downto 0)
                                  := (others => '0');
begin
  -- [ask
  -- up to the next multiple of a box, or up to the end
  process (all)
    variable edge : unsigned(BB downto 0);
  begin
    edge := BEATS - resize(at(BB + LOW - 1 downto LOW), BB + 1);
    n    <= edge when ask > edge else ask(BB downto 0);
  end process;

  m_axi_araddr  <= std_logic_vector(at);
  m_axi_arlen   <= std_logic_vector(resize(n - 1, 8));
  m_axi_arsize  <= std_logic_vector(to_unsigned(LOW, 3));
  m_axi_arburst <= "01";
  m_axi_arid    <= std_logic_vector(to_unsigned(ID, 2));
  m_axi_arvalid <= '1' when ask /= 0
                   and promised - gone <= ROOM - BEATS else '0';
  m_axi_rready  <= '1';                           -- the room is there
  -- ]ask
  go            <= not m_axis_tvalid or m_axis_tready;

  process (clk)
  begin
    if rising_edge(clk) then
      done <= '0';
      if start = '1' and busy = '0' then
        at     <= address;
        ask    <= resize(shift_right(resize(size, 25) + DW / 8 - 1,
                                     LOW), ask'length);
        out_n  <= resize(shift_right(resize(size, 25) + DW / 8 - 1,
                                     LOW), ask'length);
        tail_n <= size(LOW - 1 downto 0);
        failed <= '0';
        busy   <= '1';
      end if;
      -- [boxes
      if m_axi_arvalid = '1' and m_axi_arready = '1' then
        promised <= promised + n;
        ask      <= ask - n;
        at       <= at + shift_left(resize(n, 32), LOW);
      end if;
      if m_axi_rvalid = '1' then
        ram(to_integer(come(PW - 2 downto 0))) <= m_axi_rdata;
        come <= come + 1;
        if m_axi_rresp /= "00" then
          failed <= '1';
        end if;
      end if;
      -- ]boxes
      if go = '1' then
        m_axis_tdata  <= ram(to_integer(gone(PW - 2 downto 0)));
        m_axis_tvalid <= '0';
        if gone /= come then
          m_axis_tvalid <= '1';
          m_axis_tlast  <= '0';
          m_axis_tkeep  <= (others => '1');
          gone          <= gone + 1;
          out_n         <= out_n - 1;
          if out_n = 1 then
            m_axis_tlast <= '1';
            for i in 0 to DW / 8 - 1 loop
              if tail_n /= 0 and i >= tail_n then
                m_axis_tkeep(i) <= '0';
              end if;
            end loop;
          end if;
        end if;
        if m_axis_tvalid = '1' and m_axis_tlast = '1' then
          busy <= '0';
          done <= '1';
        end if;
      end if;
      if rst = '1' then
        busy          <= '0';
        failed        <= '0';
        ask           <= (others => '0');
        promised      <= (others => '0');
        come          <= (others => '0');
        gone          <= (others => '0');
        m_axis_tvalid <= '0';
      end if;
    end if;
  end process;
end architecture;
