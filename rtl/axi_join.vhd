library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.axi_pkg.all;

-- Up to four masters share one port. The upper ID bits say who it was.
entity axi_join is
  generic (N : positive := 4);
  port (clk, rst : in  std_logic;
        m_aw     : in  ax_v(0 to N - 1);
        m_awrdy  : out std_logic_vector(0 to N - 1);
        m_w      : in  w_v(0 to N - 1);
        m_wrdy   : out std_logic_vector(0 to N - 1);
        m_b      : out b_v(0 to N - 1);
        m_ar     : in  ax_v(0 to N - 1);
        m_arrdy  : out std_logic_vector(0 to N - 1);
        m_r      : out r_v(0 to N - 1);
        m_rrdy   : in  std_logic_vector(0 to N - 1);
        s_aw     : out ax_t;
        s_awrdy  : in  std_logic;
        s_w      : out w_t;
        s_wrdy   : in  std_logic;
        s_b      : in  b_t;                               -- always taken
        s_ar     : out ax_t;
        s_arrdy  : in  std_logic;
        s_r      : in  r_t;
        s_rrdy   : out std_logic);
end entity;

architecture rtl of axi_join is
  signal ww, rw : natural range 0 to N - 1 := 0;
  signal wbusy  : std_logic := '0';
  signal aw_open, w_open : std_logic := '0';        -- not yet taken
  signal rbusy  : std_logic := '0';

  function mark(a : ax_t; m : natural) return ax_t is
    variable x : ax_t := a;
  begin
    x.id(3 downto 2) := std_logic_vector(to_unsigned(m, 2));
    return x;
  end function;
begin
  -- [route
  process (all)
  begin
    m_awrdy <= (others => '0');
    m_wrdy  <= (others => '0');
    m_arrdy <= (others => '0');
    m_b     <= (others => s_b);
    m_r     <= (others => s_r);
    s_aw    <= AX_NONE;
    s_w     <= W_NONE;
    s_ar    <= AX_NONE;
    s_rrdy  <= '0';
    for m in 0 to N - 1 loop
      if ww = m then                      -- both at the same time
        s_aw       <= mark(m_aw(m), m);
        s_aw.valid <= m_aw(m).valid and aw_open;
        m_awrdy(m) <= s_awrdy and aw_open;
        s_w        <= m_w(m);
        s_w.valid  <= m_w(m).valid and w_open;
        m_wrdy(m)  <= s_wrdy and w_open;
      end if;
      if rbusy = '1' and rw = m then
        s_ar       <= mark(m_ar(m), m);
        m_arrdy(m) <= s_arrdy;
      end if;
      if unsigned(s_b.id(3 downto 2)) /= m then
        m_b(m).valid <= '0';
      end if;
      if unsigned(s_r.id(3 downto 2)) = m then
        s_rrdy <= m_rrdy(m);
      else
        m_r(m).valid <= '0';
      end if;
    end loop;
  end process;
  -- ]route

  process (clk)
    variable k : natural range 0 to N - 1;
  begin
    if rising_edge(clk) then
      if s_aw.valid = '1' and s_awrdy = '1' then
        aw_open <= '0';
      end if;
      if s_w.valid = '1' and s_w.last = '1' and s_wrdy = '1' then
        w_open <= '0';
      end if;
      if wbusy = '1' then
        wbusy <= aw_open or w_open;
      else
        for i in N downto 1 loop
          k := (ww + i) mod N;
          if m_aw(k).valid = '1' then
            ww      <= k;
            wbusy   <= '1';
            aw_open <= '1';
            w_open  <= '1';
          end if;
        end loop;
      end if;
      if rbusy = '0' then
        for i in N downto 1 loop
          k := (rw + i) mod N;
          if m_ar(k).valid = '1' then
            rw    <= k;
            rbusy <= '1';
          end if;
        end loop;
      elsif s_arrdy = '1' then
        rbusy <= '0';
      end if;
      if rst = '1' then
        wbusy   <= '0';
        aw_open <= '0';
        w_open  <= '0';
        rbusy   <= '0';
      end if;
    end if;
  end process;
end architecture;
