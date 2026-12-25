library ieee;
use ieee.std_logic_1164.all;

-- Two checksums, one byte at a time, the lowest bit first
package crc_pkg is
  function crc16(c : std_logic_vector(15 downto 0);
                 b : std_logic_vector(7 downto 0))
    return std_logic_vector;
  function crc32(c : std_logic_vector(31 downto 0);
                 b : std_logic_vector(7 downto 0))
    return std_logic_vector;
end package;

package body crc_pkg is
  -- [crc
  -- [step
  function step(c, poly : std_logic_vector; b : std_logic_vector)
    return std_logic_vector is
    variable r : std_logic_vector(c'length - 1 downto 0) := c;
    variable x : std_logic;
  begin
    for i in 0 to 7 loop
      x := r(0) xor b(b'low + i);
      r := '0' & r(r'high downto 1);
      if x = '1' then
        r := r xor poly;
      end if;
    end loop;
    return r;
  end function;
  -- ]step

  -- CRC-16/X-25 and the CRC-32 of Ethernet, both mirrored
  function crc16(c : std_logic_vector(15 downto 0);
                 b : std_logic_vector(7 downto 0))
    return std_logic_vector is
  begin
    return step(c, x"8408", b);
  end function;

  function crc32(c : std_logic_vector(31 downto 0);
                 b : std_logic_vector(7 downto 0))
    return std_logic_vector is
  begin
    return step(c, x"EDB88320", b);
  end function;
  -- ]crc
end package body;
