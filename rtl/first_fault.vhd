library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Watches the answers to a processor (AXI4-Lite, one access at a time)
-- and keeps the address of the first one with an error. (Exercise 12.6)
entity first_fault is
  port (clk, rst : in  std_logic;
        clear    : in  std_logic;
        awaddr   : in  std_logic_vector(31 downto 0);
        awvalid  : in  std_logic;
        awready  : in  std_logic;
        araddr   : in  std_logic_vector(31 downto 0);
        arvalid  : in  std_logic;
        arready  : in  std_logic;
        bresp    : in  std_logic_vector(1 downto 0);
        bvalid   : in  std_logic;
        bready   : in  std_logic;
        rresp    : in  std_logic_vector(1 downto 0);
        rvalid   : in  std_logic;
        rready   : in  std_logic;
        address  : out std_logic_vector(31 downto 0) := (others => '0');
        writing  : out std_logic := '0';
        code     : out std_logic_vector(1 downto 0) := "00";
        faults   : out unsigned(15 downto 0) := (others => '0'));
end entity;

architecture rtl of first_fault is
  signal last_aw, last_ar : std_logic_vector(31 downto 0)
                            := (others => '0');
begin
  -- [body
  process (clk)
    variable bad_b, bad_r : boolean;
  begin
    if rising_edge(clk) then
      if awvalid = '1' and awready = '1' then
        last_aw <= awaddr;
      end if;
      if arvalid = '1' and arready = '1' then
        last_ar <= araddr;
      end if;
      bad_b := bvalid = '1' and bready = '1' and bresp(1) = '1';
      bad_r := rvalid = '1' and rready = '1' and rresp(1) = '1';
      if (bad_b or bad_r) and faults /= x"FFFF" then
        faults <= faults + 1;
      end if;
      if faults = 0 and bad_b then
        address <= last_aw;
        writing <= '1';
        code    <= bresp;
      elsif faults = 0 and bad_r then
        address <= last_ar;
        writing <= '0';
        code    <= rresp;
      end if;
      if rst = '1' or clear = '1' then
        faults <= (others => '0');
        code   <= "00";
      end if;
    end if;
  end process;
  -- ]body
end architecture;
