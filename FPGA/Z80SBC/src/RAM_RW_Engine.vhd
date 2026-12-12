library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity ram_rw_engine is
  port (
    clk_fpga  : in    std_logic; -- 50 MHz
    nreset    : in    std_logic; -- active-low reset
    start     : in    std_logic; -- 1-cycle pulse to initiate 1 byte access
    rd        : in    std_logic; -- '0' = read, '1' = write
    addr_in   : in    std_logic_vector(19 downto 0);
    din       : in    std_logic_vector(7 downto 0);
    dout      : out   std_logic_vector(7 downto 0);
    busy      : out   std_logic; -- '1' while byte transaction is in progress
    done      : out   std_logic; -- '1' for 1 clock when byte completes
    ram_addr  : out   std_logic_vector(19 downto 0);
    ram_rd_n  : out   std_logic; -- active-low read strobe
    ram_wr_n  : out   std_logic; -- active-low write strobe
    ram_data  : inout std_logic_vector(7 downto 0)
  );
end entity;

architecture rtl of ram_rw_engine is
  type state_t is (S_IDLE, S_SETUP, S_WAIT1, S_WAIT2, S_SAMPLE, S_DONE);
  signal state     : state_t := S_IDLE;
  signal dir_write : std_logic := '0';
  signal wr_latch  : std_logic_vector(7 downto 0) := (others => '0');
begin

  busy <= '0' when state = S_IDLE else '1';

  -- Drive inout RAM bus only during active write states; otherwise high-Z
  ram_data <= wr_latch when (state = S_SETUP or state = S_WAIT1 or state = S_WAIT2 or state = S_SAMPLE) and dir_write = '1'
              else (others => 'Z');

  process (clk_fpga, nreset)
  begin
    if nreset = '0' then
      state     <= S_IDLE;
      dir_write <= '0';
      wr_latch  <= (others => '0');
      dout      <= (others => '0');
      done      <= '0';
      ram_addr  <= (others => '0');
      ram_rd_n  <= '1';
      ram_wr_n  <= '1';
    elsif rising_edge(clk_fpga) then
      done <= '0';

      case state is
        when S_IDLE =>
          ram_rd_n <= '1';
          ram_wr_n <= '1';
          if start = '1' then
            ram_addr  <= addr_in;
            dir_write <= rd;
            wr_latch  <= din;
            if rd = '0' then
              ram_rd_n <= '0';
            else
              ram_wr_n <= '0';
            end if;
            state <= S_SETUP;
          end if;

        when S_SETUP =>
          state <= S_WAIT1;

        when S_WAIT1 =>
          state <= S_WAIT2;

        when S_WAIT2 =>
          if dir_write = '0' then
            dout <= ram_data;
          end if;
          state <= S_SAMPLE;

        when S_SAMPLE =>
          ram_rd_n <= '1';
          ram_wr_n <= '1';
          done     <= '1';
          state    <= S_DONE;

        when S_DONE =>
          state <= S_IDLE;
      end case;
    end if;
  end process;
end architecture;