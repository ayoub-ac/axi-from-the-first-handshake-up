library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- N streams share one output. The choice is made between two packets.
entity axis_mux is
  generic (N : positive := 2; DW : positive := 32);
  port (clk, rst      : in  std_logic;
        s_axis_tdata  : in  std_logic_vector(N * DW - 1 downto 0);
        s_axis_tkeep  : in  std_logic_vector(N * DW / 8 - 1 downto 0);
        s_axis_tlast  : in  std_logic_vector(N - 1 downto 0);
        s_axis_tvalid : in  std_logic_vector(N - 1 downto 0);
        s_axis_tready : out std_logic_vector(N - 1 downto 0);
        m_axis_tdata  : out std_logic_vector(DW - 1 downto 0);
        m_axis_tkeep  : out std_logic_vector(DW / 8 - 1 downto 0);
        m_axis_tlast  : out std_logic;
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic);
end entity;

architecture rtl of axis_mux is
  constant KW : positive := DW / 8;
  signal who  : natural range 0 to N - 1 := 0;
  signal busy : std_logic := '0';
begin
  -- [body
  process (all)
  begin
    m_axis_tdata  <= (others => '0');
    m_axis_tkeep  <= (others => '0');
    m_axis_tlast  <= '0';
    m_axis_tvalid <= '0';
    s_axis_tready <= (others => '0');
    for i in 0 to N - 1 loop
      if i = who then
        m_axis_tdata     <= s_axis_tdata(i * DW + DW - 1 downto i * DW);
        m_axis_tkeep     <= s_axis_tkeep(i * KW + KW - 1 downto i * KW);
        m_axis_tlast     <= s_axis_tlast(i);
        m_axis_tvalid    <= s_axis_tvalid(i) and busy;
        s_axis_tready(i) <= m_axis_tready and busy;
      end if;
    end loop;
  end process;

  -- [choice
  process (clk)
    variable k : natural range 0 to N - 1;
  begin
    if rising_edge(clk) then
      if busy = '0' then
        for i in N downto 1 loop                 -- the nearest one wins
          k := (who + i) mod N;
          if s_axis_tvalid(k) = '1' then
            who  <= k;
            busy <= '1';
          end if;
        end loop;
      elsif m_axis_tvalid = '1' and m_axis_tready = '1'
            and m_axis_tlast = '1' then
        busy <= '0';
      end if;
      if rst = '1' then
        busy <= '0';
      end if;
    end if;
  end process;
  -- ]choice
  -- ]body
end architecture;
