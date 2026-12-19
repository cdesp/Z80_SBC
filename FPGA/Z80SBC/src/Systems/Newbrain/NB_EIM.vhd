library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.defs_pkg.all;

-- Newbrain Expansion Interface Module (EIM).
--
-- Port $FF is selected by the high I/O-address byte B:
--   B.0 = 1: EIM control.  A.0 enables paging and A.2 selects the
--            alternate set of eight page registers.
-- Port $02 writes A into a page register:
--   B.7..B.5 select the slot (0..7), and B.4 selects primary/alternate.
entity NB_EIM is
    port (
        CLK_FPGA    : in  std_logic;
        nRESET      : in  std_logic;
        EIM_ENABLE  : in  std_logic;
        Z80_IORQ_N  : in  std_logic;
        Z80_WR_N    : in  std_logic;
        Z80_ADDR    : in  std_logic_vector(15 downto 0);
        Z80_DATA    : in  std_logic_vector(7 downto 0);
        Z80_WAIT_N  : out std_logic;
        -- High while the EIM is applying all eight MMU mappings. External
        -- logic can defer an NMI until this mapping update completes.
        NMI_DEFER   : out std_logic;
        MMU_INTF    : out t_mmu_intf
    );
end entity NB_EIM;

architecture rtl of NB_EIM is
    type t_page_set is array (0 to 7) of std_logic_vector(7 downto 0);

    -- Physical flash page containing $FF in every byte.  This represents a
    -- Newbrain page for which ChipExists(Page) would return false.
    constant C_EMPTY_PAGE : std_logic_vector(7 downto 0) := x"BF";

    -- Match TNBMemory.SetPageInSlot: the Newbrain page high bit carries the
    -- ROM/RAM attribute and is not part of the page lookup (Page AND $7F).
    -- Translate known Newbrain pages to FPGA physical pages; an unknown page
    -- maps to C_EMPTY_PAGE so reads return $FF and writes target flash.
    function translate_nb_page(nb_page : std_logic_vector(7 downto 0))
        return std_logic_vector is
        variable page_id : std_logic_vector(7 downto 0);
    begin
        page_id := '0' & nb_page(6 downto 0);

        case page_id is
            -- Newbrain ROM pages
            when x"7A" => return x"05"; -- 122 -> 5 A000
            when x"79" => return x"06"; -- 121 -> 6 C000
            when x"78" => return x"09"; -- 120 -> 9 E000
            when x"77" => return x"0A"; -- 119 -> 10 CPM
            when x"7B" => return x"0B"; -- 123 -> 11 POS
            when x"7C" => return x"0C"; -- 124 -> 12 MTV
            when x"7D" => return x"0D"; -- 125 -> 13 ACI

            -- Newbrain RAM pages
            when x"6B" => return x"C1"; -- 107 -> 193
            when x"6A" => return x"C2"; -- 106 -> 194
            when x"69" => return x"C3"; -- 105 -> 195
            when x"68" => return x"C4"; -- 104 -> 196
            when x"67" => return x"0E"; -- 103 -> 14
            when x"66" => return x"0F"; -- 102 -> 15
            when x"65" => return x"10"; -- 101 -> 16
            when x"64" => return x"11"; -- 100 -> 17
            when x"63" => return x"12"; -- 99  -> 18
            when x"62" => return x"13"; -- 98  -> 19
            when x"61" => return x"14"; -- 97  -> 20
            when x"60" => return x"15"; -- 96  -> 21  --MAX UP TO 1B=27
            when others => return C_EMPTY_PAGE;
        end case;
    end function;

    -- Empty-page defaults match Newbrain ChipExists(Page) = false.  Software
    -- can program both sets while paging is disabled, then enable the desired
    -- set via port $FF.
    signal primary_pages : t_page_set := (x"BF", x"BF", x"BF", x"BF",
                                          x"BF", x"BF", x"BF", x"BF");
    signal alternate_pages : t_page_set := (x"BF", x"BF", x"BF", x"BF",
                                            x"BF", x"BF", x"BF", x"BF");

    signal page_enabled : std_logic := '0';
    signal alt_set      : std_logic := '0';
    signal io_write_seen : std_logic := '0';

    -- A control write can change the active register set.  Apply all eight
    -- active registers with a low MMU write-enable clock between each write.
    signal apply_pending : std_logic := '0';
    signal apply_gap     : std_logic := '0';
    signal apply_slot    : integer range 0 to 7 := 0;

    signal mmu_we   : std_logic := '0';
    signal mmu_bank : std_logic_vector(2 downto 0) := (others => '0');
    signal mmu_page : std_logic_vector(7 downto 0) := (others => '0');

    
begin
    MMU_INTF.FPGA_MMU_WE   <= mmu_we;
    MMU_INTF.FPGA_MMU_BANK <= mmu_bank;
    MMU_INTF.FPGA_MMU_PAGE <= mmu_page;
    NMI_DEFER              <= apply_pending;

    process (CLK_FPGA, nRESET)
        variable slot : integer range 0 to 7;
    begin
        if nRESET = '0' then
            primary_pages   <= (C_EMPTY_PAGE, C_EMPTY_PAGE, C_EMPTY_PAGE, C_EMPTY_PAGE, C_EMPTY_PAGE, C_EMPTY_PAGE, C_EMPTY_PAGE, C_EMPTY_PAGE);
            alternate_pages <= (C_EMPTY_PAGE, C_EMPTY_PAGE, C_EMPTY_PAGE, C_EMPTY_PAGE, C_EMPTY_PAGE, C_EMPTY_PAGE, C_EMPTY_PAGE, C_EMPTY_PAGE);
            page_enabled    <= '0';
            alt_set         <= '0';
            io_write_seen   <= '0';
            apply_pending   <= '0';
            apply_gap       <= '0';
            apply_slot      <= 0;
            mmu_we          <= '0';
            mmu_bank        <= (others => '0');
            mmu_page        <= (others => '0');
            Z80_WAIT_N      <= '1';
        elsif rising_edge(CLK_FPGA) then
            -- MMU writes are single FPGA-clock strobes.
            mmu_we <= '0';
            Z80_WAIT_N      <= '1';    
            if EIM_ENABLE = '1' then
                -- EIM exists only on Newbrain subtype 3.
--                page_enabled  <= '0';
--                alt_set       <= '0';
--                io_write_seen <= '0';
--                apply_pending <= '0';
--                apply_gap     <= '0';
--            else
                -- A Z80 I/O cycle can span several FPGA clocks.  Consume it
                -- once only, and re-arm after the write cycle is released.
                if Z80_IORQ_N = '1' or Z80_WR_N = '1' then
                    io_write_seen <= '0';
                end if;

                if apply_pending = '1' then
                    Z80_WAIT_N      <= '0';
                    if apply_gap = '0' then
                        -- One-clock MMU write strobe for the current slot.
                        mmu_we   <= '1';
                        mmu_bank <= std_logic_vector(to_unsigned(apply_slot, 3));
                        if alt_set = '1' then
                            mmu_page <= alternate_pages(apply_slot);
                        else
                            mmu_page <= primary_pages(apply_slot);
                        end if;
                        apply_gap <= '1';
                    else
                        -- Keep FPGA_MMU_WE low for one complete clock before
                        -- asserting it again for the following bank.
                        apply_gap <= '0';
                        if apply_slot = 7 then
                            apply_pending <= '0';
                            apply_slot    <= 0;
                        else
                            apply_slot <= apply_slot + 1;
                        end if;
                    end if;

                elsif Z80_IORQ_N = '0' and Z80_WR_N = '0' and io_write_seen = '0' then
                    io_write_seen <= '1';

                    -- OUT (B:$FF),A: B.0 selects the EIM control register.
                    if Z80_ADDR(7 downto 0) = x"FF" and Z80_ADDR(8)='1' then
                        
                        page_enabled <= Z80_DATA(0);
                        alt_set      <= Z80_DATA(2);                        

            --todo: make it like delphi set it always according to alt
                        if (page_enabled /= Z80_DATA(0) or alt_set /= Z80_DATA(2) ) and
                        -- Enabling paging, or changing active set while it is
                        -- enabled, must refresh every live MMU slot.
                          Z80_DATA(0) = '1' then
                            apply_pending <= '1';
                            apply_gap     <= '0';
                            apply_slot    <= 0;
                        end if;

                    -- OUT (B:$02),A: B.7..B.5 selects slot; B.4 selects set.
                    -- Translate the Newbrain page number before storing it in
                    -- either EIM register set or presenting it to the MMU.
                    elsif Z80_ADDR(7 downto 0) = x"02" then
                        slot := to_integer(unsigned(Z80_ADDR(15 downto 13)));

                        if Z80_ADDR(12) = '1' then
                            alternate_pages(slot) <= translate_nb_page(Z80_DATA);
                        else
                            primary_pages(slot) <= translate_nb_page(Z80_DATA);
                        end if;

                        -- A write to the currently selected set changes that
                        -- slot immediately when EIM paging is enabled.
                        if page_enabled = '1' and Z80_ADDR(12) = alt_set then
                            mmu_we   <= '1';
                            mmu_bank <= std_logic_vector(to_unsigned(slot, 3));
                            mmu_page <= translate_nb_page(Z80_DATA);
                        end if;
                    end if;
                end if;
            end if;
        end if;
    end process;
end architecture rtl;