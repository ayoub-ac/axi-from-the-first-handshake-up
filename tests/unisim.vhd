-- The two primitives of AMD that the tests need, as far as we use them:
-- with these models everything can be simulated without Vivado.
library ieee;
use ieee.std_logic_1164.all;
package vcomponents is
  component BUFG is port (O : out std_logic; I : in std_logic); end component;
  component IDDR is
    generic (DDR_CLK_EDGE : string := "OPPOSITE_EDGE");
    port (Q1, Q2 : out std_logic; C, CE, D, R, S : in std_logic);
  end component;
end package;

library ieee;
use ieee.std_logic_1164.all;
entity BUFG is port (O : out std_logic; I : in std_logic); end entity;
architecture model of BUFG is
begin
  O <= I;
end architecture;

library ieee;
use ieee.std_logic_1164.all;
entity IDDR is
  generic (DDR_CLK_EDGE : string := "OPPOSITE_EDGE");
  port (Q1, Q2 : out std_logic; C, CE, D, R, S : in std_logic);
end entity;
architecture model of IDDR is
  signal r1, f1 : std_logic := '0';
begin
  assert DDR_CLK_EDGE = "SAME_EDGE_PIPELINED" severity failure;
  r1 <= D when rising_edge(C);
  f1 <= D when falling_edge(C);
  Q1 <= r1 when rising_edge(C);
  Q2 <= f1 when rising_edge(C);
end architecture;
