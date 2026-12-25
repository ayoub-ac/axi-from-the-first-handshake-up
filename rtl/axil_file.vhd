library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.axi_pkg.all;

-- N registers on AXI4-Lite. q: what the program has written, hit: it
-- writes now, d: what the program reads.
entity axil_file is
  generic (N : positive := 16; AW : positive := 6);
  port (clk, rst : in  std_logic;
        awaddr   : in  std_logic_vector(AW - 1 downto 0);
        awvalid  : in  std_logic;
        awready  : out std_logic;
        wdata    : in  std_logic_vector(31 downto 0);
        wstrb    : in  std_logic_vector(3 downto 0);
        wvalid   : in  std_logic;
        wready   : out std_logic;
        bresp    : out std_logic_vector(1 downto 0) := "00";
        bvalid   : out std_logic := '0';
        bready   : in  std_logic;
        araddr   : in  std_logic_vector(AW - 1 downto 0);
        arvalid  : in  std_logic;
        arready  : out std_logic;
        rdata    : out std_logic_vector(31 downto 0) := (others => '0');
        rresp    : out std_logic_vector(1 downto 0) := "00";
        rvalid   : out std_logic := '0';
        rready   : in  std_logic;
        q        : out word_v(0 to N - 1) := (others => x"00000000");
        hit      : out std_logic_vector(0 to N - 1) := (others => '0');
        d        : in  word_v(0 to N - 1));
end entity;

architecture rtl of axil_file is
  signal wr, rd : std_logic;
begin
  -- [body
  wr      <= awvalid and wvalid and (bready or not bvalid);
  awready <= wr;
  wready  <= wr;
  rd      <= arvalid and (rready or not rvalid);
  arready <= rd;

  process (clk)
    variable k : natural range 0 to 2 ** (AW - 2) - 1;
  begin
    if rising_edge(clk) then
      hit <= (others => '0');
      if bready = '1' then
        bvalid <= '0';
      end if;
      if wr = '1' then
        k      := to_integer(unsigned(awaddr(AW - 1 downto 2)));
        bvalid <= '1';
        bresp  <= "10";                                   -- SLVERR
        if k < N then
          bresp  <= "00";
          hit(k) <= '1';
          for i in 0 to 3 loop
            if wstrb(i) = '1' then
              q(k)(8 * i + 7 downto 8 * i)
                <= wdata(8 * i + 7 downto 8 * i);
            end if;
          end loop;
        end if;
      end if;
      if rready = '1' then
        rvalid <= '0';
      end if;
      if rd = '1' then
        k      := to_integer(unsigned(araddr(AW - 1 downto 2)));
        rvalid <= '1';
        rresp  <= "10";
        rdata  <= x"00000000";
        if k < N then
          rresp <= "00";
          rdata <= d(k);
        end if;
      end if;
      if rst = '1' then
        q      <= (others => x"00000000");
        hit    <= (others => '0');
        bvalid <= '0';
        rvalid <= '0';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
