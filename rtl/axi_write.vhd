library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Stream to memory. The words wait in boxes of BEATS words. A full box
-- becomes one burst, so the bus never has to wait for the stream.
entity axi_write is
  generic (DW    : positive := 32;                        -- 32 or 64
           BEATS : positive := 16;                        -- 2, 4, 8, 16
           ID    : natural  := 0);                        -- 0 to 3
  port (clk, rst      : in  std_logic;
        start         : in  std_logic;                    -- one clock
        address       : in  unsigned(31 downto 0);        -- whole words
        room          : in  unsigned(23 downto 0);        -- in bytes
        busy          : out std_logic := '0';
        done          : out std_logic := '0';             -- one clock
        bytes         : out unsigned(23 downto 0);
        failed        : out std_logic := '0';
        too_long      : out std_logic := '0';
        s_axis_tdata  : in  std_logic_vector(DW - 1 downto 0);
        s_axis_tkeep  : in  std_logic_vector(DW / 8 - 1 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axi_awid    : out std_logic_vector(1 downto 0);
        m_axi_awaddr  : out std_logic_vector(31 downto 0);
        m_axi_awlen   : out std_logic_vector(7 downto 0);
        m_axi_awsize  : out std_logic_vector(2 downto 0);
        m_axi_awburst : out std_logic_vector(1 downto 0);
        m_axi_awvalid : out std_logic;
        m_axi_awready : in  std_logic;
        m_axi_wdata   : out std_logic_vector(DW - 1 downto 0);
        m_axi_wstrb   : out std_logic_vector(DW / 8 - 1 downto 0);
        m_axi_wlast   : out std_logic := '0';
        m_axi_wvalid  : out std_logic := '0';
        m_axi_wready  : in  std_logic;
        m_axi_bid     : in  std_logic_vector(1 downto 0);
        m_axi_bresp   : in  std_logic_vector(1 downto 0);
        m_axi_bvalid  : in  std_logic;
        m_axi_bready  : out std_logic);
end entity;

architecture rtl of axi_write is
  function log2(n : positive) return natural is
  begin
    for i in 0 to 10 loop
      if 2 ** i = n then
        return i;
      end if;
    end loop;
    return 0;
  end function;
  constant LOW : natural := log2(DW / 8);                 -- in a word
  constant BB  : natural := log2(BEATS);                  -- in a box

  type state_t is (IDLE, FILL, SKIP, FINISH);
  subtype word_t is std_logic_vector(DW + DW / 8 - 1 downto 0);
  type ram_t is array (0 to 4 * BEATS - 1) of word_t;
  type addr_t is array (0 to 3) of unsigned(31 downto 0);
  type len_t is array (0 to 3) of unsigned(BB - 1 downto 0);
  signal ram      : ram_t := (others => (others => '0'));
  signal box_addr : addr_t := (others => (others => '0'));
  signal box_len  : len_t := (others => (others => '0'));
  signal state    : state_t := IDLE;
  signal at       : unsigned(31 downto 0) := (others => '0');
  signal left     : unsigned(23 downto 0) := (others => '0');
  signal word     : unsigned(BB - 1 downto 0) := (others => '0');
  signal beat     : unsigned(BB - 1 downto 0) := (others => '0');
  signal q        : word_t := (others => '0');
  signal take, go : std_logic;
  -- how many boxes are full, requested, sent and answered, modulo 8
  signal full, asked, sent, answered : unsigned(2 downto 0) := "000";

  function count(keep : std_logic_vector) return natural is
    variable n : natural range 0 to keep'length := 0;
  begin
    for i in keep'range loop
      if keep(i) = '1' then
        n := n + 1;
      end if;
    end loop;
    return n;
  end function;
begin
  -- [fill
  s_axis_tready <= '1' when state = SKIP or
                   (state = FILL and full - answered < 4) else '0';
  take          <= s_axis_tvalid and s_axis_tready;

  process (clk)
    variable last_word : boolean;
  begin
    if rising_edge(clk) then
      done <= '0';
      case state is
        when IDLE =>
          if start = '1' then
            at       <= address;
            left     <= room;
            bytes    <= (others => '0');
            busy     <= '1';
            failed   <= '0';
            too_long <= '0';
            state    <= FILL;
          end if;
        when FILL =>
          if take = '1' then
            last_word := s_axis_tlast = '1' or left <= DW / 8;
            ram(to_integer(full(1 downto 0) & word))
              <= s_axis_tkeep & s_axis_tdata;
            box_len(to_integer(full(1 downto 0))) <= word;
            if word = 0 then
              box_addr(to_integer(full(1 downto 0))) <= at;
            end if;
            word  <= word + 1;
            at    <= at + DW / 8;
            left  <= left - DW / 8;
            bytes <= bytes + count(s_axis_tkeep);
            if last_word or and at(BB + LOW - 1 downto LOW) = '1' then
              full <= full + 1;                    -- this box is ready
              word <= (others => '0');
            end if;
            if s_axis_tlast = '1' then
              state <= FINISH;
            elsif last_word then
              too_long <= '1';
              state    <= SKIP;
            end if;
          end if;
        when SKIP =>                              -- nobody wants the rest
          if take = '1' and s_axis_tlast = '1' then
            state <= FINISH;
          end if;
        when FINISH =>
          if answered = full then
            busy  <= '0';
            done  <= '1';
            state <= IDLE;
          end if;
      end case;
      if m_axi_bvalid = '1' then
        answered <= answered + 1;
        if m_axi_bresp /= "00" then
          failed <= '1';
        end if;
      end if;
      if rst = '1' then
        state    <= IDLE;
        busy     <= '0';
        failed   <= '0';
        too_long <= '0';
        full     <= "000";
        answered <= "000";
        word     <= (others => '0');
      end if;
    end if;
  end process;
  -- ]fill

  -- [send
  m_axi_awaddr  <= std_logic_vector(
                     box_addr(to_integer(asked(1 downto 0))));
  m_axi_awlen   <= std_logic_vector(resize(
                     box_len(to_integer(asked(1 downto 0))), 8));
  m_axi_awsize  <= std_logic_vector(to_unsigned(LOW, 3));
  m_axi_awburst <= "01";
  m_axi_awid    <= std_logic_vector(to_unsigned(ID, 2));
  m_axi_awvalid <= '1' when asked /= full else '0';
  m_axi_bready  <= '1';
  (m_axi_wstrb, m_axi_wdata) <= q;
  go            <= not m_axi_wvalid or m_axi_wready;

  process (clk)
  begin
    if rising_edge(clk) then
      if m_axi_awvalid = '1' and m_axi_awready = '1' then
        asked <= asked + 1;
      end if;
      if go = '1' then
        q            <= ram(to_integer(sent(1 downto 0) & beat));
        m_axi_wvalid <= '0';
        m_axi_wlast  <= '0';
        if sent /= full then            -- does not wait for awready
          m_axi_wvalid <= '1';
          beat         <= beat + 1;
          if beat = box_len(to_integer(sent(1 downto 0))) then
            m_axi_wlast <= '1';
            beat        <= (others => '0');
            sent        <= sent + 1;
          end if;
        end if;
      end if;
      if rst = '1' then
        asked        <= "000";
        sent         <= "000";
        beat         <= (others => '0');
        m_axi_wvalid <= '0';
      end if;
    end if;
  end process;
  -- ]send
end architecture;
