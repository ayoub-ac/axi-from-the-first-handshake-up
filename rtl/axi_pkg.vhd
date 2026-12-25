library ieee;
use ieee.std_logic_1164.all;

-- The channels of AXI4 as records. ready goes the other way, alone.
package axi_pkg is
  -- [types
  type ax_t is record                               -- AW and AR
    id    : std_logic_vector(3 downto 0);
    addr  : std_logic_vector(31 downto 0);
    len   : std_logic_vector(7 downto 0);
    size  : std_logic_vector(2 downto 0);
    burst : std_logic_vector(1 downto 0);
    valid : std_logic;
  end record;
  type w_t is record
    data  : std_logic_vector(31 downto 0);
    strb  : std_logic_vector(3 downto 0);
    last  : std_logic;
    valid : std_logic;
  end record;
  type b_t is record
    id    : std_logic_vector(3 downto 0);
    resp  : std_logic_vector(1 downto 0);
    valid : std_logic;
  end record;
  type r_t is record
    id    : std_logic_vector(3 downto 0);
    data  : std_logic_vector(31 downto 0);
    resp  : std_logic_vector(1 downto 0);
    last  : std_logic;
    valid : std_logic;
  end record;
  -- ]types
  subtype word_t is std_logic_vector(31 downto 0);
  type word_v is array (natural range <>) of word_t;
  type ax_v is array (natural range <>) of ax_t;
  type w_v is array (natural range <>) of w_t;
  type b_v is array (natural range <>) of b_t;
  type r_v is array (natural range <>) of r_t;

  constant AX_NONE : ax_t := (id => x"0", addr => x"00000000",
    len => x"00", size => "000", burst => "01", valid => '0');
  constant W_NONE : w_t := (data => x"00000000", strb => x"0",
    last => '0', valid => '0');
  constant B_NONE : b_t := (id => x"0", resp => "00", valid => '0');
  constant R_NONE : r_t := (id => x"0", data => x"00000000",
    resp => "00", last => '0', valid => '0');

  constant NOBODY : natural := 2;                   -- no slave there
  function owner(addr : std_logic_vector) return natural;
end package;

package body axi_pkg is
  -- [owner
  function owner(addr : std_logic_vector) return natural is
  begin
    case addr(31 downto 28) is
      when x"0"   => return 0;                      -- 00000000
      when x"4"   => return 1;                      -- 40000000
      when others => return NOBODY;
    end case;
  end function;
  -- ]owner
end package body;
