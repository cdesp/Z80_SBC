--------------------------------------------------------------------------------
-- Z80_NMI_Handler.vhd
--
-- Purpose:
--   Amstrad CPC "tool switcher" front-end. Listens to a PS/2 keyboard byte
--   stream for F2 / F3 / F4 make codes, intercepts them so they never reach
--   the CPC's own keyboard handler, fires an NMI while the interrupted map is
--   still active, and waits for the completed $0066 vector fetch. The Z80
--   clock is then held high while the live 8-bank MMU configuration is saved
--   and bank 0 is changed to the tool page. On RETN (ED 45), the clock is
--   held after the completed second opcode fetch while the saved MMU mapping
--   is restored, before RETN can begin its stack reads. The
--   module arms an opcode monitor that watches for "ED 45" (RETN). On RETN
--   it restores the previously saved MMU configuration before RETN's stack
--   reads. A TOOLS_ACTIVE
--   output is asserted for the whole duration of the session (from key
--   acceptance through to completed restore) so external logic can gate
--   or route MMU/PS2 signals accordingly.
--
-- Structure (matches the agreed outline):
--   entity
--     constants
--     signals
--     PS2 key receiver
--     Tool selector
--     MMU context save
--     NMI generator
--     $0066 vector detector
--     MMU write sequencer
--     Z80 opcode monitor (ED 45 / RETN)
--     MMU restore sequencer
--   architecture
--
-- Notes / assumptions (please adjust to match your board's actual bus naming
-- if it differs):
--   * sPS2_BTRDY is a one-clock strobe indicating a new PS/2 byte is present
--     on sPS2_DATA.
--   * The MMU exposes 8 bank registers, one byte each, written via a simple
--     addr/data/we bus (MMU_ADDR/MMU_DATA/MMU_WE). Replace this with your
--     actual MMU write protocol if it's different (e.g. I/O port writes).
--   * CPU_A/CPU_D are the Z80 address/data bus, CPU_M1_n/CPU_MREQ_n/CPU_RD_n
--     are active-low Z80 control signals, standard Z80 bus conventions.
--   * NMI_n is active-low, pulsed for a fixed number of clocks.
--------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity Z80_NMI_Handler is
    generic (
        NMI_PULSE_CYCLES : integer := 13   -- length of NMI_n low pulse, in CLK_IN cycles
    );
    port (
        -- Full-rate FPGA system clock (e.g. 50 MHz). Do NOT feed this a
        -- divided-down clock: the ED-45/RETN opcode monitor and the
        -- $0066 vector detector both need to reliably catch single Z80
        -- bus cycles (M1_n/MREQ_n/RD_n asserted together), and the NMI
        -- pulse timing is defined in CLK_IN cycles. Running at the full
        -- 50 MHz gives comfortable oversampling margin versus the Z80
        -- bus rate and avoids missed/metastable samples.
        CLK_IN        : in  std_logic;
        reset_n       : in  std_logic;

        -- PS/2 byte stream interface (level-held req/ack handshake):
        --   sPS2_BTRDY stays '1' while a byte is available on sPS2_DATA.
        --   To fetch the next byte, this module pulses sPS2_READ='1' for
        --   one CLK_IN cycle; sPS2_BTRDY then drops and rises again once
        --   the next byte has arrived.
        sPS2_BTRDY    : in  std_logic;                      -- byte-ready level
        sPS2_DATA     : in  std_logic_vector(7 downto 0);   -- received byte
        sPS2_READ     : out std_logic;                      -- ack pulse, 1 cycle
        sNMIClear     : out std_logic;                      -- ack pulse, 1 cycle active low
        sNewByteForNMI: in std_logic;                       -- active high

        -- Flag: high for one cycle whenever a byte is consumed by this
        -- module (F2/F3/F4 make codes) and must NOT be forwarded to the
        -- CPC keyboard handler.
        oKey_Consumed : out std_logic;
        NMI_Key       : out std_logic;  

        -- Z80 bus (for $0066 vector fetch detection and ED 45 RETN detection)
        CPU_A         : in  std_logic_vector(15 downto 0);
        CPU_D         : in  std_logic_vector(7 downto 0);
        CPU_M1_n      : in  std_logic;
        CPU_MREQ_n    : in  std_logic;
        CPU_RD_n      : in  std_logic;
        CPU_WR_n      : in  std_logic;

        -- NMI output to Z80
        NMI_n         : out std_logic;

        -- Active-high NMI defer request. A tool-key request remains queued
        -- until every external operation using this signal has completed.
        NMI_DEFER     : in  std_logic;

        --Stack Pointer
        Z80_SP        : out std_logic_vector(15 downto 0);

        -- High from the moment a tool key (F2/F3/F4) is accepted until
        -- the MMU restore sequence completes and the module returns to
        -- idle. Use this to route/gate external MMU and PS/2 signals
        -- (e.g. force MMU bank visibility to the tool page, or block
        -- other PS/2-driven logic) while a tool session is in progress.
        TOOLS_ACTIVE  : out std_logic;

        -- Internal active-low Z80 clock-hold request.  The top level already
        -- implements wait states by holding LCLOCK high; this request is
        -- combined with that existing hold path and does not add an FPGA pin.
        Z80_HOLD_N    : out std_logic;

        -- MMU write interface (8 banks, byte-wide, simple addr/data/we bus)
        MMU_ADDR      : out std_logic_vector(2 downto 0);   -- bank index 0..7
        MMU_DATA      : out std_logic_vector(7 downto 0);   -- bank value to write
        MMU_WE        : out std_logic;                      -- write strobe

        -- Live MMU bank values, read continuously for context-save purposes.
        -- (Replace with actual readback signals from your MMU block.)
        MMU_BANK0_IN  : in  std_logic_vector(7 downto 0);
        MMU_BANK1_IN  : in  std_logic_vector(7 downto 0);
        MMU_BANK2_IN  : in  std_logic_vector(7 downto 0);
        MMU_BANK3_IN  : in  std_logic_vector(7 downto 0);
        MMU_BANK4_IN  : in  std_logic_vector(7 downto 0);
        MMU_BANK5_IN  : in  std_logic_vector(7 downto 0);
        MMU_BANK6_IN  : in  std_logic_vector(7 downto 0);
        MMU_BANK7_IN  : in  std_logic_vector(7 downto 0)
    );
end entity Z80_NMI_Handler;

architecture rtl of Z80_NMI_Handler is

    ----------------------------------------------------------------------
    -- constants
    ----------------------------------------------------------------------
    constant C_PS2_MAKE_F0     : std_logic_vector(7 downto 0) := x"F0"; -- break prefix
    
    constant C_PS2_F1          : std_logic_vector(7 downto 0) := x"05";
    constant C_PS2_F2          : std_logic_vector(7 downto 0) := x"06";
    constant C_PS2_F3          : std_logic_vector(7 downto 0) := x"04";
    constant C_PS2_F4          : std_logic_vector(7 downto 0) := x"0C";
    constant C_PS2_F5          : std_logic_vector(7 downto 0) := x"03";
--    constant C_PS2_F6          : std_logic_vector(7 downto 0) := x"03";

    constant C_TOOL_PAGE_F2    : std_logic_vector(7 downto 0) := x"85";  --flash page for Atlas Debugger
    constant C_TOOL_PAGE_F3    : std_logic_vector(7 downto 0) := x"95";  --flash page for Atlas Debugger 2
    constant C_TOOL_PAGE_F4    : std_logic_vector(7 downto 0) := x"8F";  --flash page for FILESELECT  
    constant C_TOOL_PAGE_F5    : std_logic_vector(7 downto 0) := x"94";  --flash page for FILESELECT  2


    constant C_NMI_VECTOR      : std_logic_vector(15 downto 0) := x"0066"; 

    constant C_OPCODE_ED       : std_logic_vector(7 downto 0) := x"ED";
    constant C_OPCODE_RETN     : std_logic_vector(7 downto 0) := x"45";

    ----------------------------------------------------------------------
    -- signals
    ----------------------------------------------------------------------
    -- PS/2 receiver
    --   ps2_hs_state drives the BTRDY/READ handshake itself.
    --   ps2_break_pending tracks whether the byte we are about to service
    --   is the break code following an F0 prefix (orthogonal to the
    --   handshake state machine).
    type ps2_hs_state_t is (PS2_S_WAIT, PS2_S_ACK, PS2_S_CLEAR, PS2_S_WAIT_TOOL);
    signal ps2_hs_state     : ps2_hs_state_t := PS2_S_WAIT;
    signal ps2_break_pending : std_logic := '0';

    -- Tool selector
    signal tool_page_reg   : std_logic_vector(7 downto 0) := (others => '0');
    signal tool_request     : std_logic := '0';  -- one-cycle pulse: valid F2/F3/F4 seen

    -- MMU context save (shadow copy of all 8 banks, latched at trigger time)
    type mmu_banks_t is array (0 to 7) of std_logic_vector(7 downto 0);
    signal saved_banks     : mmu_banks_t := (others => (others => '0'));
    signal context_valid   : std_logic := '0';

    -- NMI generator
    signal nmi_pulse_cnt   : integer range 0 to NMI_PULSE_CYCLES := 0;
    signal nmi_active      : std_logic := '0';
    signal nmi_request     : std_logic := '0'; -- one-cycle pulse requesting NMI start

    -- Top-level sequencer state
    type seq_state_t is (
        SEQ_IDLE,        -- waiting for a tool key
        SEQ_DO_NMI,
        SEQ_WAIT_VECTOR, -- wait for active Z80 fetch at $0066 (NMI ack)
        SEQ_ENTRY_HOLD,  -- clock held high before $0066 fetch completes
        SEQ_SAVE_CTX,    -- latch current MMU banks while held
        SEQ_WR_BANK0,    -- write tool page into bank 0 while held
        SEQ_ENTRY_SETTLE,-- wait one full FPGA clock for map/CE/data settle
        SEQ_WAIT_RETN,   -- monitor for ED 45 (RETN), tool is running
        SEQ_EXIT_HOLD,   -- clock held high after completed ED 45 fetch
        SEQ_RESTORE,      -- write saved banks back
        SEQ_RESTORE_W,
        SEQ_EXIT_SETTLE  -- wait one full FPGA clock before RETN stack reads
    );
    signal seq_state       : seq_state_t := SEQ_IDLE;

    -- $0066 vector detector. Detect the qualified M1 memory-read while it is
    -- active, then hold the Z80 clock before the fetch completes. Releasing
    -- the hold after bank 0 changes completes this fetch from the tool page.
    signal nmi_vector_active   : std_logic := '0';
    signal nmi_vector_active_d : std_logic := '0';
    signal nmi_vector_done     : std_logic := '0';

    -- Z80 opcode monitor (ED 45 / RETN)
    signal m1_active       : std_logic := '0';
    signal m1_active_d     : std_logic := '0';
    signal opcode_shadow   : std_logic_vector(7 downto 0) := (others => '0');
    signal last_opcode     : std_logic_vector(7 downto 0) := (others => '0');
    signal saw_ed          : std_logic := '0';
    signal retn_detected   : std_logic := '0';

    -- MMU write sequencer (writes tool page to bank 0)
    signal mmu_wr_active   : std_logic := '0';
    signal mmu_wr_addr     : std_logic_vector(2 downto 0) := (others => '0');
    signal mmu_wr_data     : std_logic_vector(7 downto 0) := (others => '0');
    signal mmu_wr_strobe   : std_logic := '0';

    -- MMU restore sequencer (writes all 8 saved banks back, one per cycle)
    signal restore_idx     : integer range 0 to 7 := 0;
    signal restore_active  : std_logic := '0';
    signal restore_done    : std_logic := '0';

    signal ps2_toolkey_held : std_logic;  -- add near ps2_break_pending

    signal sp_cap_reg       : std_logic_vector(15 downto 0) := (others => '0');
    signal nmi_armed : std_logic := '0';
    signal push_cnt : integer range 0 to 2 := 0;
    signal cpu_wr_n_d : std_logic;

    
begin

 

    process (CLK_IN, reset_n)
    begin
        if reset_n = '0' then
            ps2_hs_state      <= PS2_S_WAIT;
            ps2_break_pending <= '0';
            ps2_toolkey_held  <= '0';
            tool_request      <= '0';
            tool_page_reg     <= (others => '0');
            oKey_Consumed     <= '0';
            sPS2_READ         <= '0';
            nmi_key           <= '0';    
            sNMIClear         <= '1'; --active low            
        elsif rising_edge(CLK_IN) then
            tool_request  <= '0';
            oKey_Consumed <= '0';
            sPS2_READ     <= '0';
            sNMIClear     <= '1'; --one tick only
            case ps2_hs_state is
                when PS2_S_WAIT =>
                    if sPS2_BTRDY = '1' and sNewByteForNMI='1' then
                        if ps2_break_pending = '0' then
                            if sPS2_DATA = C_PS2_MAKE_F0 and nmi_key='1' then
                                -- Break prefix. If a tool key is currently
                                -- held, this F0 belongs to ITS break
                                -- sequence -> swallow it too, so the CPC
                                -- decoder never sees an orphaned F0.
                                ps2_break_pending <= '1';
                                if ps2_toolkey_held = '1' then
                                    oKey_Consumed <= '1';
                                end if;
                            elsif sPS2_DATA = C_PS2_F2 then
                                tool_page_reg    <= C_TOOL_PAGE_F2;
                                tool_request     <= '1';
                                oKey_Consumed    <= '1';
                                ps2_toolkey_held <= '1';
                                nmi_key <= '1';    
                            elsif sPS2_DATA = C_PS2_F3 then
                                tool_page_reg    <= C_TOOL_PAGE_F3;
                                tool_request     <= '1';
                                oKey_Consumed    <= '1';
                                ps2_toolkey_held <= '1';
                                nmi_key <= '1';    
                            elsif sPS2_DATA = C_PS2_F4 then
                                tool_page_reg    <= C_TOOL_PAGE_F4;
                                tool_request     <= '1';
                                oKey_Consumed    <= '1';
                                ps2_toolkey_held <= '1';
                                nmi_key <= '1';    
                            elsif sPS2_DATA = C_PS2_F5 then
                                tool_page_reg    <= C_TOOL_PAGE_F5;
                                tool_request     <= '1';
                                oKey_Consumed    <= '1';
                                ps2_toolkey_held <= '1';
                                nmi_key <= '1';    

                            else --not our key reject it by clear sNewByteForNMI
                                sNMIClear<='0';
                            end if;                            
                        else
                            -- this byte is the break code itself
                            if sPS2_DATA = C_PS2_F2 or
                               sPS2_DATA = C_PS2_F3 or
                               sPS2_DATA = C_PS2_F4 or
                               sPS2_DATA = C_PS2_F5 then
                                oKey_Consumed    <= '1';
                                ps2_toolkey_held <= '0';
                                nmi_key <= '1';    
                            end if;
                            ps2_break_pending <= '0';
                        end if;
                        
                        if nmi_key = '1' then
                          sPS2_READ    <= '1';
                          ps2_hs_state <= PS2_S_ACK;
                        end if;
                    end if;

                when PS2_S_ACK =>
                    ps2_hs_state <= PS2_S_CLEAR;

                when PS2_S_CLEAR =>
                    if ps2_toolkey_held = '0' and nmi_key = '1' then
                        nmi_key <= '0'; --we got all key scans                        
                        ps2_hs_state <= PS2_S_WAIT_TOOL;
                    elsif sPS2_BTRDY = '0' then
                        ps2_hs_state <= PS2_S_WAIT;
                    end if;
    
                when PS2_S_WAIT_TOOL =>
                      if TOOLS_ACTIVE='0' then 
                         ps2_hs_state <= PS2_S_WAIT; 
                      end if;
            end case;
        end if;
    end process;

    ----------------------------------------------------------------------
    -- Tool selector
    --   tool_request / tool_page_reg from the PS2 receiver above are
    --   simply passed to the top-level sequencer, which is the only
    --   consumer. Kept as a distinct block per the agreed structure so it
    --   is easy to extend (e.g. debounce, key-repeat lockout) later.
    ----------------------------------------------------------------------
    -- (logic folded into seq_state process below; tool_request/tool_page_reg
    --  are the outputs of this stage)

    ----------------------------------------------------------------------
    -- MMU context save
    --   On entry to SEQ_SAVE_CTX, latch all 8 live bank values.
    ----------------------------------------------------------------------
    process (CLK_IN, reset_n)
    begin
        if reset_n = '0' then
            saved_banks   <= (others => (others => '0'));
            context_valid <= '0';
        elsif rising_edge(CLK_IN) then
            if seq_state = SEQ_SAVE_CTX then
                saved_banks(0) <= MMU_BANK0_IN;
                saved_banks(1) <= MMU_BANK1_IN;
                saved_banks(2) <= MMU_BANK2_IN;
                saved_banks(3) <= MMU_BANK3_IN;
                saved_banks(4) <= MMU_BANK4_IN;
                saved_banks(5) <= MMU_BANK5_IN;
                saved_banks(6) <= MMU_BANK6_IN;
                saved_banks(7) <= MMU_BANK7_IN;
                context_valid  <= '1';
            elsif seq_state = SEQ_IDLE then
                context_valid <= '0';
            end if;
        end if;
    end process;

    ----------------------------------------------------------------------
    -- NMI generator
    --   Generates a fixed-width active-low pulse on NMI_n whenever
    --   nmi_request is pulsed. Independent of the MMU write sequencer -
    --   both are kicked off together from SEQ_WR_BANK0 but run as separate
    --   pieces of logic.
    ----------------------------------------------------------------------
    process (CLK_IN, reset_n)
    begin
        if reset_n = '0' then
            nmi_active    <= '0';
            nmi_pulse_cnt <= 0;
            NMI_n         <= '1';
        elsif rising_edge(CLK_IN) then
            if nmi_request = '1' and nmi_active = '0' then
                nmi_active    <= '1';
                nmi_pulse_cnt <= 0;
                NMI_n         <= '0';
            elsif nmi_active = '1' then
                if nmi_pulse_cnt = NMI_PULSE_CYCLES - 1 then
                    nmi_active <= '0';
                    NMI_n      <= '1';
                else
                    nmi_pulse_cnt <= nmi_pulse_cnt + 1;
                end if;
            end if;
        end if;
    end process;

    ----------------------------------------------------------------------
    -- $0066 vector detector
    --   Qualify an opcode fetch with M1/MREQ/RD all active low. Unlike the
    --   RETN detector, this active indication is used immediately so that
    --   the vector fetch completes only after the tool page is installed.
    ----------------------------------------------------------------------
    nmi_vector_active <= '1' when (CPU_M1_n = '0' and CPU_MREQ_n = '0' and
                                    CPU_RD_n = '0' and CPU_A = C_NMI_VECTOR)
                         else '0';

    process (CLK_IN, reset_n)
    begin
        if reset_n = '0' then
            nmi_vector_active_d <= '0';
            nmi_vector_done     <= '0';
        elsif rising_edge(CLK_IN) then
            nmi_vector_active_d <= nmi_vector_active;
            nmi_vector_done <= '1' when nmi_vector_active_d = '1' and nmi_vector_active = '0' else '0';
        end if;
    end process;

    ----------------------------------------------------------------------
    -- MMU write sequencer
    --   Writes the requested tool page into bank 0 only. Other banks are
    --   left untouched at this stage; the tool itself may remap further
    --   banks later through the normal MMU interface.
    ----------------------------------------------------------------------
    process (CLK_IN, reset_n)
    begin
        if reset_n = '0' then
            mmu_wr_active <= '0';
            mmu_wr_strobe <= '0';
            mmu_wr_addr   <= (others => '0');
            mmu_wr_data   <= (others => '0');
        elsif rising_edge(CLK_IN) then
            mmu_wr_strobe <= '0'; -- default: one-cycle strobe

            if seq_state = SEQ_WR_BANK0  and mmu_wr_active = '0' then
                mmu_wr_addr   <= "000";           -- bank 0
                mmu_wr_data   <= tool_page_reg;
                mmu_wr_strobe <= '1';
                mmu_wr_active <= '1';
            elsif seq_state /= SEQ_WR_BANK0 then
                mmu_wr_active <= '0';
            end if;
        end if;
    end process;

    ----------------------------------------------------------------------
    -- Z80 opcode monitor (ED 45 / RETN detector)
    --   Watches M1 opcode fetches. Detects the two-byte sequence ED 45
    --   (RETN). Only armed while seq_state = SEQ_WAIT_RETN.
    ----------------------------------------------------------------------
    m1_active <= '1' when (CPU_M1_n = '0' and CPU_MREQ_n = '0' and CPU_RD_n = '0')
                 else '0';

    process (CLK_IN, reset_n)
    begin
        if reset_n = '0' then
            saw_ed        <= '0';
            retn_detected <= '0';
            last_opcode   <= (others => '0');
            opcode_shadow <= (others => '0');
            m1_active_d   <= '0';
        elsif rising_edge(CLK_IN) then
            retn_detected <= '0'; -- default: one-cycle pulse
            m1_active_d   <= m1_active;

            if seq_state = SEQ_WAIT_RETN then
                if m1_active = '1' then
                    -- fetch cycle in progress; keep capturing the latest
                    -- sample, do NOT evaluate it yet.
                    opcode_shadow <= CPU_D;
                elsif m1_active_d = '1' and m1_active = '0' then
                    -- falling edge: the fetch cycle just ended, so
                    -- opcode_shadow now holds the final, settled byte.
                    last_opcode <= opcode_shadow;

                    if saw_ed = '1' and opcode_shadow = C_OPCODE_RETN then
                        retn_detected <= '1';
                        saw_ed        <= '0';
                    elsif opcode_shadow = C_OPCODE_ED then
                        saw_ed <= '1';
                    else
                        saw_ed <= '0';
                    end if;
                end if;
            else
                saw_ed <= '0';
            end if;
        end if;
    end process;

    -- Latching the NMI return-stack address (CPU_A on the second NMI push
    -- write).  CPU_A is SP_initial - 2 at that point: it points to the PC
    -- saved by the Z80 NMI acknowledge sequence and must be supplied
    -- unchanged to RETN.  It is therefore intentionally not adjusted by +2.
    process (CLK_IN, reset_n)
    begin
        if reset_n = '0' then
            nmi_armed  <= '0';
            push_cnt   <= 0;
            cpu_wr_n_d <= '1';
            sp_cap_reg <= (others => '0');
        elsif rising_edge(CLK_IN) then
            cpu_wr_n_d <= CPU_WR_n;

            if nmi_request = '1' and nmi_active = '0' then
                nmi_armed <= '1';
                push_cnt  <= 0;
            elsif nmi_vector_done = '1' then
                nmi_armed <= '0';
            elsif nmi_armed = '1' and CPU_MREQ_n = '0' and CPU_WR_n = '0' and cpu_wr_n_d = '1' then
                -- An NMI performs exactly two stack writes. Saturate after
                -- the second one so an unexpected extra observed write cannot
                -- increment push_cnt beyond its declared 0..2 range.
                if push_cnt = 0 then
                    push_cnt <= 1;
                elsif push_cnt = 1 then
                    sp_cap_reg <= CPU_A;
                    push_cnt   <= 2;
                end if;
            end if;
        end if;
    end process;
    Z80_SP <= sp_cap_reg;
    ----------------------------------------------------------------------
    -- MMU restore sequencer
    --   On entry to SEQ_RESTORE, writes all 8 saved bank values back to
    --   the MMU, one bank per clock cycle, using the saved shadow copy
    --   (never live MMU values).
    ----------------------------------------------------------------------
    process (CLK_IN, reset_n, tool_page_reg)
    begin
        if reset_n = '0' then
            restore_active <= '0';
            restore_idx    <= 0;
            restore_done   <= '0';
        elsif rising_edge(CLK_IN) then
            restore_done <= '0';

            if seq_state = SEQ_RESTORE then
                if restore_active = '0' then
                    restore_active <= '1';
                    restore_idx    <= 0;
                elsif restore_idx = 7 then
                    restore_active <= '0';
                    restore_done   <= '1';
                else
                    restore_idx <= restore_idx + 1;
                end if;
          --  else
          --      restore_active <= '0';
          --      restore_idx    <= 0;
            end if;
        end if;
    end process;

    -- MMU output bus mux: the write sequencer (bank 0, tool entry) and the
    -- restore sequencer (all 8 banks, saved context) share the single MMU
    -- write port. They are never active at the same time (mutually
    -- exclusive sequencer states), so a simple mux is sufficient.
    process (seq_state, mmu_wr_addr, mmu_wr_data, mmu_wr_strobe,
             restore_active, restore_idx, saved_banks, tool_page_reg)
    begin
        if seq_state = SEQ_WR_BANK0 then
            -- Drive for the complete state, allowing the synchronous MMU to
            -- capture bank 0 on the following CLK_IN edge.
            MMU_ADDR <= "000";
            MMU_DATA <= tool_page_reg;
            MMU_WE   <= '1';
        elsif seq_state = SEQ_RESTORE and restore_active = '1' then
            MMU_ADDR <= std_logic_vector(to_unsigned(restore_idx, 3));
            MMU_DATA <= saved_banks(restore_idx);
            MMU_WE   <= '1';
        elsif seq_state = SEQ_RESTORE_W and restore_active = '1' then   --wait 1 clock to settle the address
            MMU_ADDR <= std_logic_vector(to_unsigned(restore_idx, 3));
            MMU_DATA <= saved_banks(restore_idx);
            MMU_WE   <= '0';
        else
            MMU_ADDR <= (others => '0');
            MMU_DATA <= (others => '0');
            MMU_WE   <= '0';
        end if;
    end process;

    ----------------------------------------------------------------------
    -- Top-level sequencer
    --   Ties all the blocks above together:
    --     IDLE -> DO_NMI -> WAIT_VECTOR -> ENTRY_HOLD -> SAVE_CTX
    --           -> WR_BANK0 -> ENTRY_SETTLE -> WAIT_RETN -> EXIT_HOLD
    --           -> RESTORE -> EXIT_SETTLE -> IDLE
    ----------------------------------------------------------------------
    process (CLK_IN, reset_n)
    begin
        if reset_n = '0' then
            seq_state   <= SEQ_IDLE;
            nmi_request <= '0';
        elsif rising_edge(CLK_IN) then
            nmi_request <= '0'; -- default: one-cycle pulse

            case seq_state is
                when SEQ_IDLE =>
                    if tool_request = '1' then
                        seq_state <= SEQ_DO_NMI;
                    end if;

                when SEQ_DO_NMI =>
                    -- Keep the accepted tool-key request pending until every
                    -- external NMI defer source is clear. This preserves the
                    -- original MMU map and leaves NMI_n inactive while, for
                    -- example, NB_EIM applies all eight mappings.
                    if NMI_DEFER = '0' then
                        -- Original MMU map remains active during the Z80's
                        -- automatic NMI PC push.
                        nmi_request <= '1';
                        seq_state   <= SEQ_WAIT_VECTOR;
                    end if;

                when SEQ_WAIT_VECTOR =>
                    if nmi_vector_active = '1' then
                        seq_state <= SEQ_ENTRY_HOLD;
                    end if;

                when SEQ_ENTRY_HOLD =>
                    -- LCLOCK is now held high by Z80_HOLD_N before $0066
                    -- completes. Save the interrupted map while held.
                    seq_state <= SEQ_SAVE_CTX;

                when SEQ_SAVE_CTX =>
                    seq_state <= SEQ_WR_BANK0;

                when SEQ_WR_BANK0 =>
                    -- MMU samples this FPGA write on CLK_IN.
                    seq_state <= SEQ_ENTRY_SETTLE;

                when SEQ_ENTRY_SETTLE =>
                    -- Bank 0, EA, physical chip selection, and normal read
                    -- data direction have one complete FPGA clock to settle
                    -- before the held Z80 clock is released.
                    seq_state <= SEQ_WAIT_RETN;

                when SEQ_WAIT_RETN =>
                    if retn_detected = '1' then
                        -- ED and 45 fetches already completed. Hold before
                        -- RETN can enter its first non-M1 stack read.
                        seq_state <= SEQ_EXIT_HOLD;
                    end if;

                when SEQ_EXIT_HOLD =>
                    seq_state <= SEQ_RESTORE;

                when SEQ_RESTORE =>
                     seq_state <= SEQ_RESTORE_W;

                when SEQ_RESTORE_W =>
                    if restore_done = '1' then
                        seq_state <= SEQ_EXIT_SETTLE;
                    else
                        seq_state <= SEQ_RESTORE;
                    end if;

                when SEQ_EXIT_SETTLE =>
                    -- Keep the clock held for a full FPGA clock after the
                    -- final bank write before RETN reads its old stack.
                    seq_state <= SEQ_IDLE;

                when others =>
                    seq_state <= SEQ_IDLE;
            end case;
        end if;
    end process;

    -- Existing hardware implements wait states by holding the Z80 clock high.
    -- Assert it while $0066 is active (before that fetch completes), or only
    -- after ED45 completes. Release it only after the corresponding MMU
    -- mapping settle state has elapsed.
    Z80_HOLD_N <= '0' when (seq_state = SEQ_ENTRY_HOLD or
                            seq_state = SEQ_SAVE_CTX or
                            seq_state = SEQ_WR_BANK0 or
                            seq_state = SEQ_ENTRY_SETTLE or
                            seq_state = SEQ_EXIT_HOLD or
                            seq_state = SEQ_RESTORE or
                            seq_state = SEQ_RESTORE_W or
                            seq_state = SEQ_EXIT_SETTLE)
                  else '1';

    ----------------------------------------------------------------------
    -- TOOLS_ACTIVE output
    --   Combinational: high whenever the top-level sequencer is anywhere
    --   other than SEQ_IDLE, i.e. from the accepted tool key through to
    --   the completed MMU restore. Use this externally to gate/route MMU
    --   and PS/2 signals while a tool session is in progress.
    ----------------------------------------------------------------------
    TOOLS_ACTIVE <= '0' when seq_state = SEQ_IDLE else '1';

end architecture rtl;