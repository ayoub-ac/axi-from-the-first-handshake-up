library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.axi_pkg.all;

-- Write half of the crossbar. A slave belongs to one master from the
-- address to the last word, because W has no ID.
entity axi_xbar_wr is
  port (clk, rst : in  std_logic;
        m_aw     : in  ax_v(0 to 1);
        m_awrdy  : out std_logic_vector(0 to 1);
        m_w      : in  w_v(0 to 1);
        m_wrdy   : out std_logic_vector(0 to 1);
        m_b      : out b_v(0 to 1);
        m_brdy   : in  std_logic_vector(0 to 1);
        s_aw     : out ax_v(0 to 1);
        s_awrdy  : in  std_logic_vector(0 to 1);
        s_w      : out w_v(0 to 1);
        s_wrdy   : in  std_logic_vector(0 to 1);
        s_b      : in  b_v(0 to 1);
        s_brdy   : out std_logic_vector(0 to 1));
end entity;

architecture rtl of axi_xbar_wr is
  type num_v is array (0 to 1) of natural range 0 to 2;
  type cnt_v is array (0 to 1) of unsigned(3 downto 0);
  type id_v is array (0 to 1) of std_logic_vector(3 downto 0);
  type err_t is (NONE, SWALLOW, ANSWER);
  type err_v is array (0 to 1) of err_t;
  signal want   : num_v;
  signal cur    : num_v := (0, 0);
  signal open_n : cnt_v := (x"0", x"0");
  signal may    : std_logic_vector(0 to 1);
  signal who    : num_v := (0, 0);
  signal busy, aw_open, w_open : std_logic_vector(0 to 1) := "00";
  signal err    : err_v := (NONE, NONE);
  signal err_id : id_v := (x"0", x"0");
  signal aw_go, b_end : std_logic_vector(0 to 1);
begin
  g : for m in 0 to 1 generate
    want(m) <= owner(m_aw(m).addr);
    may(m)  <= m_aw(m).valid when open_n(m) = 0
               or (cur(m) = want(m) and want(m) /= NOBODY
                   and open_n(m) < 8) else '0';
    aw_go(m) <= m_aw(m).valid and m_awrdy(m);
    b_end(m) <= m_b(m).valid and m_brdy(m);
  end generate;

  -- [route
  process (all)
  begin
    m_awrdy <= "00";
    m_wrdy  <= "00";
    m_b     <= (others => B_NONE);
    s_aw    <= (others => AX_NONE);
    s_w     <= (others => W_NONE);
    s_brdy  <= "00";
    for s in 0 to 1 loop
      for m in 0 to 1 loop
        if who(s) = m and aw_open(s) = '1' then
          s_aw(s)       <= m_aw(m);
          s_aw(s).id(3) <= '1' when m = 1 else '0';
          m_awrdy(m)    <= s_awrdy(s);
        end if;
        if who(s) = m and w_open(s) = '1' then
          s_w(s)    <= m_w(m);
          m_wrdy(m) <= s_wrdy(s);
        end if;
        if s_b(s).valid = '1' and (s_b(s).id(3) = '1') = (m = 1) then
          m_b(m)       <= s_b(s);
          m_b(m).id(3) <= '0';
          s_brdy(s)    <= m_brdy(m);
        end if;
      end loop;
    end loop;
    for m in 0 to 1 loop                           -- nobody at home
      if may(m) = '1' and want(m) = NOBODY and err(m) = NONE then
        m_awrdy(m) <= '1';
      end if;
      if err(m) = SWALLOW then
        m_wrdy(m) <= '1';
      elsif err(m) = ANSWER then
        m_b(m) <= (id => err_id(m), resp => "11", valid => '1');
      end if;
    end loop;
  end process;
  -- ]route

  process (clk)
    variable k : natural range 0 to 1;
  begin
    if rising_edge(clk) then
      -- [steps
      for s in 0 to 1 loop
        if s_aw(s).valid = '1' and s_awrdy(s) = '1' then
          aw_open(s) <= '0';
        end if;
        if (s_w(s).valid and s_w(s).last and s_wrdy(s)) = '1' then
          w_open(s) <= '0';
        end if;
        if busy(s) = '1' then
          busy(s) <= aw_open(s) or w_open(s);
        else
          for i in 2 downto 1 loop
            k := (who(s) + i) mod 2;
            if may(k) = '1' and want(k) = s then
              who(s)     <= k;
              busy(s)    <= '1';
              aw_open(s) <= '1';
              w_open(s)  <= '1';
            end if;
          end loop;
        end if;
      end loop;
      -- ]steps
      for m in 0 to 1 loop
        if aw_go(m) = '1' then
          cur(m) <= want(m);
        end if;
        if aw_go(m) = '1' and b_end(m) = '0' then
          open_n(m) <= open_n(m) + 1;
        elsif aw_go(m) = '0' and b_end(m) = '1' then
          open_n(m) <= open_n(m) - 1;
        end if;
        case err(m) is
          when NONE =>
            if aw_go(m) = '1' and want(m) = NOBODY then
              err(m)    <= SWALLOW;
              err_id(m) <= m_aw(m).id;
            end if;
          when SWALLOW =>
            if m_w(m).valid = '1' and m_w(m).last = '1' then
              err(m) <= ANSWER;
            end if;
          when ANSWER =>
            if m_brdy(m) = '1' then
              err(m) <= NONE;
            end if;
        end case;
      end loop;
      if rst = '1' then
        busy    <= "00";
        aw_open <= "00";
        w_open  <= "00";
        err     <= (others => NONE);
        open_n  <= (others => x"0");
      end if;
    end if;
  end process;
end architecture;
