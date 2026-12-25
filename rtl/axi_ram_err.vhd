library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- axi_ram in a larger area: behind its end it answers SLVERR (Ex. 7.5)
entity axi_ram_err is
  generic (AW  : positive := 12;                 -- 2**AW bytes, >= 4 KB
           SW  : positive := 16;                 -- 2**SW bytes of area
           DW  : positive := 32;
           IDW : positive := 4);
  port (clk, rst      : in  std_logic;
        s_axi_awid    : in  std_logic_vector(IDW - 1 downto 0);
        s_axi_awaddr  : in  std_logic_vector(SW - 1 downto 0);
        s_axi_awlen   : in  std_logic_vector(7 downto 0);
        s_axi_awsize  : in  std_logic_vector(2 downto 0);
        s_axi_awburst : in  std_logic_vector(1 downto 0);
        s_axi_awvalid : in  std_logic;
        s_axi_awready : out std_logic := '1';
        s_axi_wdata   : in  std_logic_vector(DW - 1 downto 0);
        s_axi_wstrb   : in  std_logic_vector(DW / 8 - 1 downto 0);
        s_axi_wlast   : in  std_logic;
        s_axi_wvalid  : in  std_logic;
        s_axi_wready  : out std_logic := '0';
        s_axi_bid     : out std_logic_vector(IDW - 1 downto 0);
        s_axi_bresp   : out std_logic_vector(1 downto 0);
        s_axi_bvalid  : out std_logic := '0';
        s_axi_bready  : in  std_logic;
        s_axi_arid    : in  std_logic_vector(IDW - 1 downto 0);
        s_axi_araddr  : in  std_logic_vector(SW - 1 downto 0);
        s_axi_arlen   : in  std_logic_vector(7 downto 0);
        s_axi_arsize  : in  std_logic_vector(2 downto 0);
        s_axi_arburst : in  std_logic_vector(1 downto 0);
        s_axi_arvalid : in  std_logic;
        s_axi_arready : out std_logic;
        s_axi_rid     : out std_logic_vector(IDW - 1 downto 0);
        s_axi_rdata   : out std_logic_vector(DW - 1 downto 0);
        s_axi_rresp   : out std_logic_vector(1 downto 0);
        s_axi_rlast   : out std_logic := '0';
        s_axi_rvalid  : out std_logic := '0';
        s_axi_rready  : in  std_logic);
end entity;

architecture rtl of axi_ram_err is
  constant BYTES : positive := DW / 8;
  function log2(n : positive) return natural is
  begin
    for i in 0 to 10 loop
      if 2 ** i = n then
        return i;
      end if;
    end loop;
    return 0;
  end function;
  constant LOW : natural := log2(BYTES);

  subtype word_t is std_logic_vector(DW - 1 downto 0);
  type ram_t is array (0 to 2 ** (AW - LOW) - 1) of word_t;
  signal ram : ram_t := (others => (others => '0'));

  -- the address of the next beat
  function step(a           : unsigned;
                len         : std_logic_vector(7 downto 0);
                size        : std_logic_vector(2 downto 0);
                burst       : std_logic_vector(1 downto 0))
    return unsigned is
    constant ONE    : unsigned(a'range) := to_unsigned(1, a'length);
    variable size_n : natural range 0 to 7;
    variable mask, n : unsigned(a'range);
  begin
    size_n := to_integer(unsigned(size));
    n := shift_left(shift_right(a, size_n) + 1, size_n);
    mask := shift_left(resize(unsigned(len), a'length) + ONE, size_n)
            - ONE;
    case burst is
      when "00"   => return a;                            -- FIXED
      when "10"   => return (a and not mask) or (n and mask); -- WRAP
      when others => return n;                            -- INCR
    end case;
  end function;

  signal waddr, raddr   : unsigned(AW - 1 downto 0) := (others => '0');
  signal wlen, rlen     : std_logic_vector(7 downto 0) := x"00";
  signal wsize, rsize   : std_logic_vector(2 downto 0) := "000";
  signal wburst, rburst : std_logic_vector(1 downto 0) := "01";
  signal beats          : unsigned(7 downto 0) := (others => '0');
  signal reading        : std_logic := '0';
  signal rid_now        : std_logic_vector(IDW - 1 downto 0);
  signal go, final      : std_logic;
  signal wout, rout     : std_logic := '0';                  -- outside
begin

  process (clk)
  begin
    if rising_edge(clk) then
      if s_axi_awvalid = '1' and s_axi_awready = '1' then
        -- [address
        waddr <= unsigned(s_axi_awaddr(AW - 1 downto 0));
        wout  <= or s_axi_awaddr(SW - 1 downto AW);
        -- ]address
        wlen          <= s_axi_awlen;
        wsize         <= s_axi_awsize;
        wburst        <= s_axi_awburst;
        s_axi_bid     <= s_axi_awid;
        s_axi_awready <= '0';
        s_axi_wready  <= '1';
      end if;
      if s_axi_wvalid = '1' and s_axi_wready = '1' then
        for i in 0 to BYTES - 1 loop
          if s_axi_wstrb(i) = '1' and wout = '0' then
            ram(to_integer(waddr(AW - 1 downto LOW)))
               (8 * i + 7 downto 8 * i)
              <= s_axi_wdata(8 * i + 7 downto 8 * i);
          end if;
        end loop;
        waddr <= step(waddr, wlen, wsize, wburst);
        if s_axi_wlast = '1' then
          s_axi_wready <= '0';
          s_axi_bvalid <= '1';
          s_axi_bresp  <= wout & '0';                      -- 2: SLVERR
        end if;
      end if;
      if s_axi_bvalid = '1' and s_axi_bready = '1' then
        s_axi_bvalid  <= '0';
        s_axi_awready <= '1';
      end if;
      if rst = '1' then
        s_axi_awready <= '1';
        s_axi_wready  <= '0';
        s_axi_bvalid  <= '0';
      end if;
    end if;
  end process;

  go            <= not s_axi_rvalid or s_axi_rready;
  final         <= '1' when beats = 0 else '0';
  s_axi_arready <= not reading or (go and final);

  process (clk)
  begin
    if rising_edge(clk) then
      if go = '1' then                            -- the output is free
        s_axi_rdata  <= ram(to_integer(raddr(AW - 1 downto LOW)));
        s_axi_rvalid <= reading;
        s_axi_rlast  <= reading and final;
        if reading = '1' then
          s_axi_rid   <= rid_now;
          s_axi_rresp <= rout & '0';
          raddr     <= step(raddr, rlen, rsize, rburst);
          beats     <= beats - 1;
          if final = '1' then
            reading <= '0';
          end if;
        end if;
      end if;
      if s_axi_arvalid = '1' and s_axi_arready = '1' then
        raddr   <= unsigned(s_axi_araddr(AW - 1 downto 0));
        rout    <= or s_axi_araddr(SW - 1 downto AW);
        rlen    <= s_axi_arlen;
        rsize   <= s_axi_arsize;
        rburst  <= s_axi_arburst;
        rid_now <= s_axi_arid;
        beats   <= unsigned(s_axi_arlen);
        reading <= '1';
      end if;
      if rst = '1' then
        reading      <= '0';
        s_axi_rvalid <= '0';
      end if;
    end if;
  end process;
end architecture;
