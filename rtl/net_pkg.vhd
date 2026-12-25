library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- ARP, a ping, and UDP over IPv4 have one thing in common: with the
-- 14 bytes of Ethernet each of them begins with a header of 42 bytes.
package net_pkg is
  subtype head_t is std_logic_vector(0 to 42 * 8 - 1);  -- byte 0 is left
  type peer_t is record
    mac     : std_logic_vector(47 downto 0);
    ip      : std_logic_vector(31 downto 0);
    port_no : std_logic_vector(15 downto 0);
  end record;
  constant NOBODY : peer_t := (x"000000000000", x"00000000", x"0000");
  type kind_t is (IS_ARP, IS_PING, IS_UDP, IS_OTHER);

  function field(h : head_t; first, bytes : natural)
    return std_logic_vector;
  function add1(a, b : unsigned(15 downto 0)) return unsigned;
end package;

package body net_pkg is
  -- [field
  function field(h : head_t; first, bytes : natural)
    return std_logic_vector is
    variable r : std_logic_vector(bytes * 8 - 1 downto 0);
  begin
    r := h(first * 8 to (first + bytes) * 8 - 1);
    return r;
  end function;

  -- the sum of the internet: what overflows is added at the right
  function add1(a, b : unsigned(15 downto 0)) return unsigned is
    variable s : unsigned(16 downto 0);
  begin
    s := ('0' & a) + b;
    return s(15 downto 0) + s(16 downto 16);
  end function;
  -- ]field
end package body;
