library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.defs_pkg.all;

entity NB_CPM is
    generic (
      CPM_DISK_START_PAGE : std_logic_vector(7 downto 0) := x"1A"; -- x"34000"
    );
  port (
    clk_fpga      : in  std_logic;
    nreset        : in  std_logic;
    -- Port 255 strobes (1 clk_fpga cycle)
    get_ready_pls : in  std_logic;
    do_cmd_pls    : in  std_logic;
    -- Paging info
    npaged        : in  std_logic; -- '1' -> Page 10 ($9FDC), '0' -> Unpaged ($FFDC)
    cpm_page      : out std_logic_vector(7 downto 0);
    cpm_base_addr : out std_logic_vector(15 downto 0);
    -- Z80 bus & raw data
    bus_ack_n     : in  std_logic;
    z80_data_raw  : in  std_logic_vector(7 downto 0);
    bank_pages    : in  t_mmu_banks;
    slot4page     : in  std_logic_vector(7 downto 0);  
    slot7page     : in  std_logic_vector(7 downto 0);
    -- Memory access via arbiter (mem_rd: '0' = read, '1' = write)
    mem_access    : out std_logic;
    mem_rd        : out std_logic;
    mem_addr      : out std_logic_vector(19 downto 0);
    mem_wdata     : out std_logic_vector(7 downto 0);
    -- Status / Result
    cmd_busy      : out std_logic;
    cpm_result    : out std_logic_vector(7 downto 0)
  );
end entity;

architecture rtl of NB_CPM is
  type state_t is (
    S_IDLE,
    -- Read NBDisc parameters while holding mem_access='1'
    S_PARAM_REQ, S_PARAM_W1, S_PARAM_W2, S_PARAM_W3, S_PARAM_LATCH, S_PARAM_NEXT,
    -- Command decode & setup
    S_DECIDE,
    -- Sector byte read (source: disk RAM or Z80 buffer)
    S_RD_REQ, S_RD_W1, S_RD_W2, S_RD_W3, S_RD_LATCH,
    -- Sector byte write (dest: Z80 buffer or disk RAM)
    S_WR_REQ, S_WR_W1, S_WR_W2, S_WR_W3, S_WR_DONE,
    -- Write CRESULT back to memory & release mem_access
    S_RES_REQ, S_RES_W1, S_RES_W2, S_RES_W3, S_RES_DONE,
    S_RST_WR_REQ, S_RST_WR_W1, S_RST_WR_W2, S_RST_WR_W3, S_RST_WR_NEXT
  );

  -- NBDisc field offsets from $1FCD
  constant OFF_CBUF_L  : unsigned(15 downto 0) := x"1FCD";
  constant OFF_CBUF_H  : unsigned(15 downto 0) := x"1FCE";
  constant OFF_CDRIVE  : unsigned(15 downto 0) := x"1FD3";
  constant OFF_CGAP    : unsigned(15 downto 0) := x"1FD4";
  constant OFF_CSECSIZ : unsigned(15 downto 0) := x"1FD5";
  constant OFF_CSEEKRA : unsigned(15 downto 0) := x"1FD7";
  constant OFF_CSECTOR : unsigned(15 downto 0) := x"1FD8";
  constant OFF_CTRACK_L: unsigned(15 downto 0) := x"1FD9";
  constant OFF_CTRACK_H: unsigned(15 downto 0) := x"1FDA";
  constant OFF_CSIDE   : unsigned(15 downto 0) := x"1FDB";
  constant OFF_CRESULT : unsigned(15 downto 0) := x"1FDC";
  constant OFF_CCOMMAN : unsigned(15 downto 0) := x"1FDD";



  constant DISK_BASE_U : unsigned(19 downto 0) :=
    resize(unsigned(CPM_DISK_START_PAGE), 20) sll 13; -- x"34000"

  signal state        : state_t := S_IDLE;
  signal param_idx    : integer range 0 to 8 := 0;
  signal rst_idx      : integer range 0 to 7 := 0;
  signal byte_idx     : unsigned(9 downto 0) := (others => '0');
  signal sec_bytes    : unsigned(9 downto 0) := to_unsigned(512, 10);

  signal r_cbuffer    : unsigned(15 downto 0) := (others => '0');
  signal r_cdrive     : std_logic_vector(7 downto 0) := (others => '0');
  signal r_csecsiz    : std_logic_vector(7 downto 0) := (others => '0');
  signal r_csector    : unsigned(7 downto 0) := (others => '0');
  signal r_ctrack     : unsigned(15 downto 0) := (others => '0');
  signal r_cside      : unsigned(0 downto 0) := (others => '0');
  signal r_ccomman    : std_logic_vector(7 downto 0) := (others => '0');

  signal disk_addr    : unsigned(19 downto 0) := (others => '0');
  signal buf_addr     : unsigned(19 downto 0) := (others => '0');
  signal data_byte    : std_logic_vector(7 downto 0) := (others => '0');
  signal is_save      : std_logic := '0'; -- '0' = Load (disk->buf), '1' = Save (buf->disk)
  signal res_reg      : std_logic_vector(7 downto 0) := x"FF";

  signal base_sel : unsigned(15 downto 0) := x"FFDC";
  signal sel_pg   : unsigned(7 downto 0);
  signal data_pg  : unsigned(7 downto 0);

  -- Physical address from 8KB page + 16-bit offset
  function page_phys_addr(pg : unsigned(7 downto 0); off16 : unsigned(15 downto 0))
    return std_logic_vector is
    variable u_pg_base : unsigned(19 downto 0);
    variable u_off     : unsigned(19 downto 0);
  begin
    u_pg_base := resize(pg, 20) sll 13;
    u_off     := resize(off16, 20);
    return std_logic_vector(u_pg_base + u_off);
  end function;

  function paged_addr(pg : unsigned(7 downto 0); off13 : unsigned(12 downto 0))
      return unsigned is
  begin
      return (resize(pg, 20) sll 13) + resize(off13, 20);
  end function;

  -- Return the physical 8 KiB page currently mapped into a CPU bank.
  function page_for_bank(banks : t_mmu_banks; bank_idx : unsigned(2 downto 0))
      return unsigned is
  begin
    case bank_idx is
      when "000" => return unsigned(banks.BANK0);
      when "001" => return unsigned(banks.BANK1);
      when "010" => return unsigned(banks.BANK2);
      when "011" => return unsigned(banks.BANK3);
      when "100" => return unsigned(banks.BANK4);
      when "101" => return unsigned(banks.BANK5);
      when "110" => return unsigned(banks.BANK6);
      when others => return unsigned(banks.BANK7);
    end case;
  end function;

  -- Translate CBUFFER's Z80 address through the latched MMU bank map.  The
  -- selected data_pg handles the normal case; reselecting a page when the
  -- byte offset crosses an 8 KiB boundary preserves correct CPU addressing.
  function buffer_phys_addr(
    banks         : t_mmu_banks;
    initial_pg    : unsigned(7 downto 0);
    initial_addr  : unsigned(15 downto 0);
    byte_offset   : unsigned(9 downto 0)
  ) return unsigned is
    variable cpu_addr : unsigned(15 downto 0);
    variable data_page : unsigned(7 downto 0);
  begin
    cpu_addr := initial_addr + resize(byte_offset, initial_addr'length);
    if cpu_addr(15 downto 13) = initial_addr(15 downto 13) then
      data_page := initial_pg;
    else
      data_page := page_for_bank(banks, cpu_addr(15 downto 13));
    end if;
    return paged_addr(data_page, cpu_addr(12 downto 0));
  end function;

  function param_addr(idx : integer; pg : unsigned(7 downto 0))
    return std_logic_vector is
  begin
    case idx is
      when 0      => return page_phys_addr(pg, OFF_CBUF_L);
      when 1      => return page_phys_addr(pg, OFF_CBUF_H);
      when 2      => return page_phys_addr(pg, OFF_CDRIVE);
      when 3      => return page_phys_addr(pg, OFF_CSECSIZ);
      when 4      => return page_phys_addr(pg, OFF_CSECTOR);
      when 5      => return page_phys_addr(pg, OFF_CTRACK_L);
      when 6      => return page_phys_addr(pg, OFF_CTRACK_H);
      when 7      => return page_phys_addr(pg, OFF_CSIDE);
      when others => return page_phys_addr(pg, OFF_CCOMMAN);
    end case;
  end function;


begin

  cpm_page      <= std_logic_vector(sel_pg);
  cpm_base_addr <= std_logic_vector(base_sel);
  cpm_result    <= res_reg;
  cmd_busy      <= '0' when state = S_IDLE else '1';

  base_sel <= x"1FDC"                     when npaged = '1' else x"1FDC"; --9FDC and FFDC = result
  sel_pg   <= unsigned(slot4page)         when npaged = '1' else unsigned(slot7page);
  data_pg  <= page_for_bank(bank_pages, r_cbuffer(15 downto 13));

  process (clk_fpga, nreset)
    variable v_trk_side : unsigned(16 downto 0);
    variable v_sec_idx  : unsigned(20 downto 0);
    variable v_byte_off : unsigned(19 downto 0);
  begin
    if nreset = '0' then
      state      <= S_IDLE;
      mem_access <= '0';
      mem_rd     <= '0';
      mem_addr   <= (others => '0');
      mem_wdata  <= (others => '0');
      param_idx  <= 0;
      rst_idx    <= 0;
      byte_idx   <= (others => '0');
      sec_bytes  <= to_unsigned(512, 10);
      r_cbuffer  <= (others => '0');
      r_cdrive   <= (others => '0');
      r_csecsiz  <= (others => '0');
      r_csector  <= (others => '0');
      r_ctrack   <= (others => '0');
      r_cside    <= (others => '0');
      r_ccomman  <= (others => '0');
      disk_addr  <= (others => '0');
      buf_addr   <= (others => '0');
      data_byte  <= (others => '0');
      is_save    <= '0';
      res_reg    <= x"FF";
    elsif rising_edge(clk_fpga) then
      case state is
        when S_IDLE =>
          mem_access <= '0';
          mem_rd     <= '0';
          if get_ready_pls = '1' then
            res_reg <= x"FF";
            state <= S_RES_REQ; --set result =255
          elsif do_cmd_pls = '1' then
            param_idx  <= 0;
            rst_idx    <= 0;
            mem_access <= '1';
            mem_rd     <= '0';
            mem_addr   <= param_addr(0, sel_pg);
            state      <= S_PARAM_REQ;
          end if;

        -- Read NBDisc fields (mem_access stays '1')
        when S_PARAM_REQ =>
          mem_access <= '1';
          mem_rd     <= '0';
          mem_addr   <= param_addr(param_idx, sel_pg);
          if bus_ack_n = '0' then
            state <= S_PARAM_W1;
          end if;

        when S_PARAM_W1 =>
          state <= S_PARAM_W2;

        when S_PARAM_W2 =>
          state <= S_PARAM_W3;

        when S_PARAM_W3 =>
          state <= S_PARAM_LATCH;

        when S_PARAM_LATCH =>
          case param_idx is
            when 0      => r_cbuffer(7 downto 0)  <= unsigned(z80_data_raw);
            when 1      => r_cbuffer(15 downto 8) <= unsigned(z80_data_raw);
            when 2      => r_cdrive               <= z80_data_raw;
            when 3      => r_csecsiz              <= z80_data_raw;
            when 4      => r_csector              <= unsigned(z80_data_raw);
            when 5      => r_ctrack(7 downto 0)   <= unsigned(z80_data_raw);
            when 6      => r_ctrack(15 downto 8)  <= unsigned(z80_data_raw);
            when 7      => r_cside(0)             <= z80_data_raw(0);
            when others => r_ccomman              <= z80_data_raw;
          end case;
          state <= S_PARAM_NEXT;

        when S_PARAM_NEXT =>
          if param_idx < 8 then
            param_idx <= param_idx + 1;
            mem_addr  <= param_addr(param_idx + 1, sel_pg);
            state     <= S_PARAM_REQ;
          else
            state <= S_DECIDE;
          end if;

        -- Decode uNBCPM command for 80DS
        when S_DECIDE =>
          if r_ccomman = x"00" then
            -- DoReset + Load sector 0 (80DS)
            r_csector  <= (others => '0');
            r_ctrack   <= (others => '0');
            r_cside    <= (others => '0');
            r_csecsiz  <= (others => '0');
            r_ccomman  <= x"06";
            sec_bytes  <= to_unsigned(512, 10);
            disk_addr  <= DISK_BASE_U;
            buf_addr   <= paged_addr(data_pg, r_cbuffer(12 downto 0));
            byte_idx   <= (others => '0');
            is_save    <= '0';
            state      <= S_RST_WR_REQ;--write the params to ram
          elsif r_ccomman = x"01" or r_ccomman = x"07" then
            res_reg <= x"00";
            state   <= S_RES_REQ;
          elsif r_ccomman = x"05" or r_ccomman = x"06" then
            if r_csector >= 10 then
              res_reg <= x"80"; -- Error: Sector >= 10
              state   <= S_RES_REQ;
            else
              if r_csecsiz = x"01" then
                sec_bytes <= to_unsigned(1024, 10);
              else
                sec_bytes <= to_unsigned(512, 10);
              end if;
              -- 80DS: ((Track * 2 + Side) * 10 + Sector) * 512
              v_trk_side := resize(r_ctrack & '0', 17) + resize(r_cside, 17);
              v_sec_idx  := resize(v_trk_side * 10, 21) + resize(r_csector, 21);
              v_byte_off := resize(v_sec_idx(10 downto 0) & "000000000", 20);
              disk_addr  <= DISK_BASE_U + v_byte_off;
              buf_addr   <= paged_addr(data_pg, r_cbuffer(12 downto 0));
              byte_idx   <= (others => '0');
              if r_ccomman = x"05" then
                is_save <= '1';
              else
                is_save <= '0';
              end if;
              state <= S_RD_REQ;
            end if;
          else
            res_reg <= x"FF";
            state   <= S_RES_REQ;
          end if;

        -- Read source byte (Load: from disk image; Save: from Z80 buffer)
        when S_RD_REQ =>
          mem_access <= '1';
          mem_rd     <= '0';
          if is_save = '0' then
            mem_addr <= std_logic_vector(disk_addr + resize(byte_idx, 20));
          else
            mem_addr <= std_logic_vector(buffer_phys_addr(bank_pages, data_pg, r_cbuffer, byte_idx));
          end if;
          if bus_ack_n = '0' then
            state <= S_RD_W1;
          end if;

        when S_RD_W1 =>
          state <= S_RD_W2;

        when S_RD_W2 =>
          state <= S_RD_W3;

        when S_RD_W3 =>
          state <= S_RD_LATCH;

        when S_RD_LATCH =>
          data_byte <= z80_data_raw;
          state     <= S_WR_REQ;

        -- Write destination byte (Load: to Z80 buffer; Save: to disk image)
        when S_WR_REQ =>
          mem_access <= '1';          
          mem_wdata  <= data_byte;
          if is_save = '0' then
            mem_addr <= std_logic_vector(buffer_phys_addr(bank_pages, data_pg, r_cbuffer, byte_idx));
          else
            mem_addr <= std_logic_vector(disk_addr + resize(byte_idx, 20));
          end if;
          if bus_ack_n = '0' then
            mem_rd     <= '1'; -- enable write
            state <= S_WR_W1;            
          end if;

        when S_WR_W1 =>         
          state <= S_WR_W2;

        when S_WR_W2 =>
          state <= S_WR_W3;

        when S_WR_W3 =>
          state <= S_WR_DONE;

        when S_WR_DONE =>
          mem_rd <= '0';
          if (byte_idx + 1) >= sec_bytes then
            res_reg <= x"00";
            state   <= S_RES_REQ;
          else
            byte_idx <= byte_idx + 1;
            state    <= S_RD_REQ;
          end if;

        -- Write CRESULT back to CPMBASE ($9FDC or $FFDC)
        when S_RES_REQ =>
          mem_access <= '1';
          mem_addr   <= page_phys_addr(sel_pg, OFF_CRESULT);
          mem_wdata  <= res_reg;
          if bus_ack_n = '0' then
            mem_rd     <= '1';  --write
            state <= S_RES_W1;
          end if;

        when S_RES_W1 =>          
          state <= S_RES_W2;

        when S_RES_W2 =>
          state <= S_RES_W3;

        when S_RES_W3 =>
          state <= S_RES_DONE;

        when S_RES_DONE =>
          mem_rd     <= '0';
          mem_access <= '0';
          state      <= S_IDLE;
        --write params to ram
        when S_RST_WR_REQ =>
          mem_access <= '1';          
          case rst_idx is
            when 0      => mem_addr <= page_phys_addr(sel_pg, OFF_CSECTOR);  mem_wdata <= x"00";
            when 1      => mem_addr <= page_phys_addr(sel_pg, OFF_CTRACK_L); mem_wdata <= x"00";
            when 2      => mem_addr <= page_phys_addr(sel_pg, OFF_CTRACK_H); mem_wdata <= x"00";
            when 3      => mem_addr <= page_phys_addr(sel_pg, OFF_CSEEKRA);  mem_wdata <= x"00";
            when 4      => mem_addr <= page_phys_addr(sel_pg, OFF_CGAP);     mem_wdata <= std_logic_vector(to_unsigned(42, 8));
            when 5      => mem_addr <= page_phys_addr(sel_pg, OFF_CSECSIZ);  mem_wdata <= x"00";
            when 6      => mem_addr <= page_phys_addr(sel_pg, OFF_CSIDE);    mem_wdata <= x"00";
            when others => mem_addr <= page_phys_addr(sel_pg, OFF_CCOMMAN);  mem_wdata <= x"06";
          end case;
          if bus_ack_n = '0' then
            state <= S_RST_WR_W1;
            mem_rd     <= '1';
          end if;

        when S_RST_WR_W1 =>
          state <= S_RST_WR_W2;

        when S_RST_WR_W2 =>
          state <= S_RST_WR_W3;

        when S_RST_WR_W3 =>
          state <= S_RST_WR_NEXT;

        when S_RST_WR_NEXT =>
          mem_rd <= '0';
          if rst_idx < 7 then
            rst_idx <= rst_idx + 1;
            state   <= S_RST_WR_REQ;
          else
            -- Τώρα κάνε το read του sector 0 (512 bytes) στον r_cbuffer
            sec_bytes <= to_unsigned(512, 10);
            disk_addr <= DISK_BASE_U;
            buf_addr  <= paged_addr(data_pg, r_cbuffer(12 downto 0));
            byte_idx  <= (others => '0');
            is_save   <= '0';
            state     <= S_RD_REQ;
          end if;

        when others =>
          mem_rd     <= '0';
          mem_access <= '0';
          state      <= S_IDLE;
      end case;
    end if;
  end process;
end architecture;