library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Stands between a processor and a block. If the block does not answer
-- in time, the wall answers with SLVERR and keeps the block outside
-- until the program lets it in again.
entity axil_wall is
  generic (LIMIT : positive := 1000);                     -- clocks
  port (clk, rst      : in  std_logic;
        clear         : in  std_logic;                    -- one clock
        closed        : out std_logic := '0';
        s_axi_awaddr  : in  std_logic_vector(31 downto 0);
        s_axi_awvalid : in  std_logic;
        s_axi_awready : out std_logic;
        s_axi_wdata   : in  std_logic_vector(31 downto 0);
        s_axi_wstrb   : in  std_logic_vector(3 downto 0);
        s_axi_wvalid  : in  std_logic;
        s_axi_wready  : out std_logic;
        s_axi_bresp   : out std_logic_vector(1 downto 0);
        s_axi_bvalid  : out std_logic;
        s_axi_bready  : in  std_logic;
        s_axi_araddr  : in  std_logic_vector(31 downto 0);
        s_axi_arvalid : in  std_logic;
        s_axi_arready : out std_logic;
        s_axi_rdata   : out std_logic_vector(31 downto 0);
        s_axi_rresp   : out std_logic_vector(1 downto 0);
        s_axi_rvalid  : out std_logic;
        s_axi_rready  : in  std_logic;
        m_axi_awaddr  : out std_logic_vector(31 downto 0);
        m_axi_awvalid : out std_logic := '0';
        m_axi_awready : in  std_logic;
        m_axi_wdata   : out std_logic_vector(31 downto 0);
        m_axi_wstrb   : out std_logic_vector(3 downto 0);
        m_axi_wvalid  : out std_logic := '0';
        m_axi_wready  : in  std_logic;
        m_axi_bresp   : in  std_logic_vector(1 downto 0);
        m_axi_bvalid  : in  std_logic;
        m_axi_bready  : out std_logic := '0';
        m_axi_araddr  : out std_logic_vector(31 downto 0);
        m_axi_arvalid : out std_logic := '0';
        m_axi_arready : in  std_logic;
        m_axi_rdata   : in  std_logic_vector(31 downto 0);
        m_axi_rresp   : in  std_logic_vector(1 downto 0);
        m_axi_rvalid  : in  std_logic;
        m_axi_rready  : out std_logic := '0');
end entity;

architecture rtl of axil_wall is
  type state_t is (IDLE, WAITING, ANSWER);
  signal state   : state_t := IDLE;
  signal reading : std_logic := '0';
  signal clocks  : natural range 0 to LIMIT := 0;
begin
  -- [front
  s_axi_awready <= '1' when state = IDLE and s_axi_awvalid = '1'
                   and s_axi_wvalid = '1' else '0';
  s_axi_wready  <= s_axi_awready;
  s_axi_arready <= '1' when state = IDLE and s_axi_awready = '0'
                   else '0';
  s_axi_bvalid  <= '1' when state = ANSWER and reading = '0' else '0';
  s_axi_rvalid  <= '1' when state = ANSWER and reading = '1' else '0';
  s_axi_rresp   <= s_axi_bresp;
  -- ]front

  -- [wall
  process (clk)
  begin
    if rising_edge(clk) then
      if m_axi_awready = '1' then
        m_axi_awvalid <= '0';
      end if;
      if m_axi_wready = '1' then
        m_axi_wvalid <= '0';
      end if;
      if m_axi_arready = '1' then
        m_axi_arvalid <= '0';
      end if;
      if clear = '1' then
        closed <= '0';
      end if;
      case state is
        when IDLE =>
          clocks <= 0;
          if s_axi_awready = '1' then
            reading       <= '0';
            m_axi_awaddr  <= s_axi_awaddr;
            m_axi_wdata   <= s_axi_wdata;
            m_axi_wstrb   <= s_axi_wstrb;
            m_axi_awvalid <= not closed;
            m_axi_wvalid  <= not closed;
            m_axi_bready  <= not closed;
            state         <= WAITING;
          elsif s_axi_arvalid = '1' then
            reading       <= '1';
            m_axi_araddr  <= s_axi_araddr;
            m_axi_arvalid <= not closed;
            m_axi_rready  <= not closed;
            state         <= WAITING;
          end if;
          if closed = '1' and (s_axi_awready or s_axi_arvalid) = '1' then
            s_axi_bresp <= "10";                   -- without a question
            s_axi_rdata <= (others => '0');
            state       <= ANSWER;
          end if;
        -- [limit
        when WAITING =>
          clocks <= clocks + 1;
          if m_axi_bvalid = '1' and m_axi_bready = '1' then
            m_axi_bready <= '0';
            s_axi_bresp  <= m_axi_bresp;
            state        <= ANSWER;
          elsif m_axi_rvalid = '1' and m_axi_rready = '1' then
            m_axi_rready <= '0';
            s_axi_bresp  <= m_axi_rresp;
            s_axi_rdata  <= m_axi_rdata;
            state        <= ANSWER;
          elsif clocks = LIMIT - 1 then            -- nobody has answered
            closed        <= '1';
            m_axi_awvalid <= '0';
            m_axi_wvalid  <= '0';
            m_axi_arvalid <= '0';
            m_axi_bready  <= '0';
            m_axi_rready  <= '0';
            s_axi_bresp   <= "10";
            s_axi_rdata   <= (others => '0');
            state         <= ANSWER;
          end if;
        -- ]limit
        when ANSWER =>
          if (reading = '0' and s_axi_bready = '1')
             or (reading = '1' and s_axi_rready = '1') then
            state <= IDLE;
          end if;
      end case;
      if rst = '1' then
        state         <= IDLE;
        closed        <= '0';
        m_axi_awvalid <= '0';
        m_axi_wvalid  <= '0';
        m_axi_arvalid <= '0';
        m_axi_bready  <= '0';
        m_axi_rready  <= '0';
      end if;
    end if;
  end process;
  -- ]wall
end architecture;
