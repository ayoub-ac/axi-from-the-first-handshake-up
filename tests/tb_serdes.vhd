library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;

-- ser_link with the models of AMD (xsim): eight wires with different
-- lengths, one bit more each time
entity tb_serdes is
end entity;

architecture tb of tb_serdes is
  constant BIT_T : time := 1.25 ns;                        -- 800 Mbit/s
  signal clk, fast : std_logic := '1';
  signal rst, train : std_logic := '1';
  signal tx     : std_logic_vector(7 downto 0) := x"00";
  signal wire_o : std_logic;
  signal wire_i, locked, good : std_logic_vector(0 to 7) := (others => '0');
  type word_t is array (0 to 7) of std_logic_vector(7 downto 0);
  signal rx     : word_t;
  signal o      : std_logic_vector(0 to 7);
begin
  clk  <= not clk after 5 ns;
  fast <= not fast after 1.25 ns;

  links : for k in 0 to 7 generate
    link : entity work.ser_link
      port map (clk, fast, rst, train, tx, o(k), wire_i(k), rx(k),
                locked(k));
    wire_i(k) <= transport o(k) after 0.6 ns + k * BIT_T;
  end generate;

  process
    variable seen : natural;
  begin
    wait for 200 ns;
    wait until falling_edge(clk);
    rst <= '0';
    for i in 1 to 400 loop
      wait until falling_edge(clk);
    end loop;
    report "@@ locked " & to_string(locked);
    train <= '0';
    -- a counter: each word that arrives is one more than the last one
    for i in 0 to 600 loop
      tx <= std_logic_vector(to_unsigned(i mod 256, 8));
      wait until falling_edge(clk);
    end loop;
    report "@@ counting " & to_string(good);
    finish;
  end process;

  watch : for k in 0 to 7 generate
    process (clk)
      variable last : unsigned(7 downto 0) := x"00";
      variable n    : natural := 0;
    begin
      if rising_edge(clk) then
        n := n + 1 when unsigned(rx(k)) = last + 1 else 0;
        last := unsigned(rx(k));
        good(k) <= '1' when n > 300 else '0';
      end if;
    end process;
  end generate;
end architecture;
