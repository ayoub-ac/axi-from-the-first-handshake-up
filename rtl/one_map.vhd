-- one_map.vhd - made from one.regs by regmap.py, do not edit
library ieee;
use ieee.std_logic_1164.all;

package one_map is
  constant A_ID                : natural := 16#00#;
  constant R_ID          : std_logic_vector(31 downto 0) := x"4F4E0100";
  constant A_STATUS            : natural := 16#04#;
  constant R_STATUS      : std_logic_vector(31 downto 0) := x"00000000";
  constant B_STATUS_TX_BUSY    : natural := 0;
  constant B_STATUS_RX_BUSY    : natural := 1;
  constant B_STATUS_TX_ERROR   : natural := 2;
  constant B_STATUS_RX_ERROR   : natural := 3;
  constant B_STATUS_TOO_LONG   : natural := 4;
  constant A_EVENTS            : natural := 16#08#;
  constant R_EVENTS      : std_logic_vector(31 downto 0) := x"00000000";
  constant B_EVENTS_TX         : natural := 0;
  constant B_EVENTS_RX         : natural := 1;
  constant A_IRQ_ENABLE        : natural := 16#0C#;
  constant R_IRQ_ENABLE  : std_logic_vector(31 downto 0) := x"00000000";
  constant A_TX_ADDRESS        : natural := 16#10#;
  constant R_TX_ADDRESS  : std_logic_vector(31 downto 0) := x"00000000";
  constant A_TX_SIZE           : natural := 16#14#;
  constant R_TX_SIZE     : std_logic_vector(31 downto 0) := x"00000000";
  constant A_RX_ADDRESS        : natural := 16#18#;
  constant R_RX_ADDRESS  : std_logic_vector(31 downto 0) := x"00000000";
  constant A_RX_ROOM           : natural := 16#1C#;
  constant R_RX_ROOM     : std_logic_vector(31 downto 0) := x"00000000";
  constant A_RX_BYTES          : natural := 16#20#;
  constant R_RX_BYTES    : std_logic_vector(31 downto 0) := x"00000000";
end package;
