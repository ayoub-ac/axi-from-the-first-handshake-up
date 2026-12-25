library ieee;
use ieee.std_logic_1164.all;

-- Looks at a stream and reports a broken rule. It can stay in the chip.
entity axis_check is
  generic (DW : positive := 32);
  port (clk, rst    : in  std_logic;
        axis_tdata  : in  std_logic_vector(DW - 1 downto 0);
        axis_tkeep  : in  std_logic_vector(DW / 8 - 1 downto 0);
        axis_tlast  : in  std_logic;
        axis_tvalid : in  std_logic;
        axis_tready : in  std_logic;
        taken_back  : out std_logic := '0';    -- valid fell without ready
        changed     : out std_logic := '0';    -- data moved while waiting
        holes       : out std_logic := '0');    -- keep with a gap
end entity;

architecture rtl of axis_check is
  -- [body
  signal waiting : std_logic := '0';
  signal before  : std_logic_vector(DW + DW / 8 downto 0);
  signal now_v   : std_logic_vector(DW + DW / 8 downto 0);
begin
  now_v <= axis_tlast & axis_tkeep & axis_tdata;

  process (clk)
  begin
    if rising_edge(clk) then
      -- [rules
      waiting <= axis_tvalid and not axis_tready;
      before  <= now_v;
      if waiting = '1' and axis_tvalid = '0' then
        taken_back <= '1';
      end if;
      if waiting = '1' and axis_tvalid = '1' and now_v /= before then
        changed <= '1';
      end if;
      -- ]rules
      if axis_tvalid = '1' then
        for i in 1 to DW / 8 - 1 loop
          if axis_tkeep(i) = '1' and axis_tkeep(i - 1) = '0' then
            holes <= '1';
          end if;
        end loop;
        if axis_tlast = '0' and axis_tkeep(DW / 8 - 1) = '0' then
          holes <= '1';                         -- short, but not the last
        end if;
      end if;
      if rst = '1' then
        waiting    <= '0';
        taken_back <= '0';
        changed    <= '0';
        holes      <= '0';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
