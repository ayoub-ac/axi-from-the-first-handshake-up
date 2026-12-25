library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.axi_pkg.all;

-- Read half of a crossbar: two masters, two slaves, round robin.
-- Bit 3 of the ID at the slave says which master has asked.
entity axi_xbar_rd is
  port (clk, rst : in  std_logic;
        m_ar     : in  ax_v(0 to 1);                      -- from masters
        m_arrdy  : out std_logic_vector(0 to 1);
        m_r      : out r_v(0 to 1);
        m_rrdy   : in  std_logic_vector(0 to 1);
        s_ar     : out ax_v(0 to 1);                      -- to slaves
        s_arrdy  : in  std_logic_vector(0 to 1);
        s_r      : in  r_v(0 to 1);
        s_rrdy   : out std_logic_vector(0 to 1));
end entity;

architecture rtl of axi_xbar_rd is
  type num_v is array (0 to 1) of natural range 0 to 2;
  type cnt_v is array (0 to 1) of unsigned(3 downto 0);
  type len_v is array (0 to 1) of unsigned(7 downto 0);
  type id_v is array (0 to 1) of std_logic_vector(3 downto 0);
  signal want    : num_v;                         -- slave that m wants
  signal cur     : num_v := (0, 0);               -- slave that m uses
  signal open_n  : cnt_v := (x"0", x"0");         -- bursts on their way
  signal may     : std_logic_vector(0 to 1);
  signal who     : num_v := (0, 0);               -- master at slave s
  signal busy    : std_logic_vector(0 to 1) := "00";
  signal err     : std_logic_vector(0 to 1) := "00";
  signal err_n   : len_v := (x"00", x"00");
  signal err_id  : id_v := (x"0", x"0");
  signal ar_go, r_end : std_logic_vector(0 to 1);
begin
  -- [may
  g : for m in 0 to 1 generate
    want(m) <= owner(m_ar(m).addr);
    may(m)  <= m_ar(m).valid when open_n(m) = 0
               or (cur(m) = want(m) and want(m) /= NOBODY
                   and open_n(m) < 8) else '0';
  end generate;
  -- ]may

  -- [route
  process (all)
  begin
    m_arrdy <= "00";
    m_r     <= (others => R_NONE);
    s_ar    <= (others => AX_NONE);
    s_rrdy  <= "00";
    for s in 0 to 1 loop
      for m in 0 to 1 loop
        if busy(s) = '1' and who(s) = m then      -- the request goes out
          s_ar(s)       <= m_ar(m);
          s_ar(s).id(3) <= '1' when m = 1 else '0';
          m_arrdy(m)    <= s_arrdy(s);
        end if;
        if s_r(s).valid = '1' and (s_r(s).id(3) = '1') = (m = 1) then
          m_r(m)       <= s_r(s);                  -- the data come back
          m_r(m).id(3) <= '0';
          s_rrdy(s)    <= m_rrdy(m);
        end if;
      end loop;
    end loop;
    for m in 0 to 1 loop                           -- nobody at home
      if may(m) = '1' and want(m) = NOBODY then
        m_arrdy(m) <= '1';
      end if;
      if err(m) = '1' then
        m_r(m) <= (id => err_id(m), data => x"00000000", resp => "11",
                   last => '0', valid => '1');
        if err_n(m) = 0 then
          m_r(m).last <= '1';
        end if;
      end if;
    end loop;
  end process;
  -- ]route

  g2 : for m in 0 to 1 generate
    ar_go(m) <= m_ar(m).valid and m_arrdy(m);
    r_end(m) <= m_r(m).valid and m_rrdy(m) and m_r(m).last;
  end generate;

  process (clk)
    variable k : natural range 0 to 1;
  begin
    if rising_edge(clk) then
      -- [choose
      for s in 0 to 1 loop
        if busy(s) = '0' then
          for i in 2 downto 1 loop                -- the other one first
            k := (who(s) + i) mod 2;
            if may(k) = '1' and want(k) = s then
              who(s)  <= k;
              busy(s) <= '1';
            end if;
          end loop;
        elsif s_arrdy(s) = '1' then
          busy(s) <= '0';
        end if;
      end loop;
      -- ]choose
      -- [count
      for m in 0 to 1 loop
        if ar_go(m) = '1' then
          cur(m) <= want(m);
        end if;
        if ar_go(m) = '1' and r_end(m) = '0' then
          open_n(m) <= open_n(m) + 1;
        elsif ar_go(m) = '0' and r_end(m) = '1' then
          open_n(m) <= open_n(m) - 1;
        end if;
        if ar_go(m) = '1' and want(m) = NOBODY then
          err(m)    <= '1';
          err_n(m)  <= unsigned(m_ar(m).len);
          err_id(m) <= m_ar(m).id;
        elsif err(m) = '1' and m_rrdy(m) = '1' then
          err_n(m) <= err_n(m) - 1;
          if err_n(m) = 0 then
            err(m) <= '0';
          end if;
        end if;
      end loop;
      -- ]count
      if rst = '1' then
        busy   <= "00";
        err    <= "00";
        open_n <= (others => x"0");
      end if;
    end if;
  end process;
end architecture;
