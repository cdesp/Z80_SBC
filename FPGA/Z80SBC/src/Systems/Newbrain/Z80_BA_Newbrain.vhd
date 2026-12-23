LIBRARY ieee;
USE ieee.std_logic_1164.all;
USE IEEE.NUMERIC_STD.ALL;
use ieee.std_logic_unsigned.all;
USE work.defs_pkg.ALL; -- Import MMU I/O address constants

ENTITY Z80_BA_Newbrain IS
    PORT (
        CLK_FPGA            : IN std_logic;
        -- Z80 Side
        CLK                 : IN STD_LOGIC;                     -- Z80 Operating Clock (e.g., 8MHz)
        nRESET              : IN STD_LOGIC;
        SystemActive        : IN std_logic;
       -- All Z80 inputs bundled together
        Z80_In_raw          : IN  t_z80_to_sys_raw;
        Z80_In              : IN  t_z80_to_system;
        -- All system outputs bundled together
        Z80_Out             : OUT t_system_to_z80;
        -- Other signals
        OTSigs_in           : IN t_ot_sigs_to_system;
        OTSigs_out          : OUT t_ot_sigs_from_system;
        -- Video registers
        VDRegs_out          : OUT t_video_regs;
        -- MMU interface to set pages in banks
        MMU_INTF            : out t_mmu_intf; 
        -- MMU Banks info
        MMU_Banks           : in t_mmu_banks
    );
END Z80_BA_Newbrain;

ARCHITECTURE behavioral OF Z80_BA_Newbrain IS
    
    -- Internal signal for I/O Address (A0-A7)
    SIGNAL Z80_IO_ADDR      : STD_LOGIC_VECTOR(7 DOWNTO 0);
    
    -- Signal to hold current wait state logic (default is no wait, '1')
    SIGNAL internal_wait_n  : STD_LOGIC; 
    
    -- 2-bit vector to hold the calculated BA inputs for the 74LS139 (B=DEV2, A=DEV1)
    SIGNAL LS139_BA_OUT : STD_LOGIC_VECTOR(1 DOWNTO 0);
    SIGNAL ISLS139 : STD_LOGIC :='1';


signal DATAin       :std_logic_vector(8-1 downto 0);
SIGNAL DATAout      : std_logic_vector(8-1 downto 0); --byte to be read by the CPU in cmd
SIGNAL snd_clk      : STD_LOGIC;
SIGNAL cpu_clk      : STD_LOGIC;
SIGNAL NB20_clk     : STD_LOGIC;
SIGNAL NB13_clk     : STD_LOGIC;
SIGNAL nINTMMU      :  STD_LOGIC:='1';
SIGNAL outputData   :  STD_LOGIC:='1';  --if we should ouput data to databus
SIGNAL FRMinton     :  STD_LOGIC:='1';
--INTERRUPTS
SIGNAL FRMint       :  STD_LOGIC:='1';  --drive the main INT z80 signal
SIGNAL COPint       :  STD_LOGIC:='1';  --drive the main INT z80 signal

--REGISTERS
signal COPCTL2 :  std_logic_vector(8-1 downto 0);  --COP STATUS
signal COPCMD :  std_logic_vector(8-1 downto 0);    --COP COMMAND
signal ENABLEREG :  std_logic_vector(8-1 downto 0);
signal VIDCTRsig :  std_logic_vector(8-1 downto 0);
signal staddr :  std_logic_vector(8-1 downto 0);
Signal svideo9:std_logic:='0'; 
Signal CLRFRM:std_logic:='1';                      --
Signal INTEN:std_logic:='1';    
Signal NBEN:std_logic:='1';                       --

Signal KB_Stop:std_logic:='0';                      --STOP KEY PRESSED FROM KEYB
Signal KBint:std_logic:='1';                      --
signal KBcount : std_logic_vector(6 DOWNTO 0);      -- counter to check the keyboard 2 downto 0 for 4mhz clock for rs232 keyboard
Signal CLRKBD:std_logic:='1';                      --
Signal CLRKBDnxt:std_logic:='1';                      --CLRKBDnxt
SIGNAL rtvon:std_logic:='0';
SIGNAL CTS:std_logic:='0';
SIGNAL RTS:std_logic:='0';
SIGNAL TX:std_logic:='0';

signal nIORQin : STD_LOGIC; 
signal nIntout : STD_LOGIC; 
signal nWRin    : std_logic;
signal nRDin    : std_logic;
signal ADDRin   : std_logic_vector(8-1 downto 0);
signal kbintIN  : std_logic;
signal kbData   : std_logic_vector(8-1 downto 0); 
SIGNAL MYCPUCLK:std_logic:='0';  --Main Cpu Clock
SIGNAL cpu_speed : integer range 0 to 255:=4;  --cpu_speed set by out 128,n

signal s_20ms_ce : std_logic;
signal COPReady  : std_logic;


CONSTANT MAINCLOCK:INTEGER :=12; --CHANGE IT ON CPU_OSC.VHD ALSO

signal io_strobe : std_logic;
signal sVideo9_pre : std_logic;


--NB Versions
signal NB_patched   : std_logic :='0';
signal NB_HASCPM    :std_logic := '0';
signal NB_HASEIM    :std_logic := '0';


--DEBUG
Signal capture: std_logic :='1';

-- signals coming from NB_COP (keyboard / tape)
signal KBintReal          : std_logic;
signal KBDOUT             : std_logic_vector(7 downto 0);
signal ps2_rd_req_sig     : std_logic;
signal nbMemAccess        : std_logic;
signal nbMemRD            : std_logic;
signal cass_addr          : std_logic_vector(19 downto 0);
signal cass_page_offset   : unsigned(19 downto 0);
signal cassette_data_byte : std_logic_vector(7 downto 0);
signal onLoading          : std_logic;
signal sEjectTape         : std_logic;
signal IS_CassErr         : std_logic;
signal cass_rd_data_flag       : std_logic;
signal cass_out_pend_flag   : std_logic;

--WHEN BITS 4-6 IS 000=REGINT, 001=CASSERR, 010=CASSIN, 011=KBD, 100=CASSOUT 
constant REGINT  : std_logic_vector(2 downto 0) := "000";
constant CASSERR : std_logic_vector(2 downto 0) := "001";
constant CASSIN  : std_logic_vector(2 downto 0) := "010";
constant KBD     : std_logic_vector(2 downto 0) := "011";
constant CASSOUT : std_logic_vector(2 downto 0) := "100";

--cpm signals
signal cpm_get_ready_pls : std_logic := '0';
signal cpm_do_cmd_pls    : std_logic := '0';
signal cpm_npaged_s      : std_logic := '1'; -- ή σήμα από MMU/ROM
signal cpm_page_s        : std_logic_vector(7 downto 0);
signal cpm_base_addr_s   : std_logic_vector(15 downto 0);
signal cpm_mem_access_s  : std_logic;
signal cpm_mem_rd_s      : std_logic;
signal cpm_mem_addr_s    : std_logic_vector(19 downto 0);
signal cpm_mem_wdata_s   : std_logic_vector(7 downto 0);
signal cpm_cmd_busy_s    : std_logic;
signal cpm_result_s      : std_logic_vector(7 downto 0);
signal s_slot4page       : std_logic_vector(7 downto 0);
signal s_slot7page       : std_logic_vector(7 downto 0);
signal s_cpm_bank_pages  : t_mmu_banks := (others => (others => '0'));
signal eim_mmu_intf      : t_mmu_intf;
signal eim_nmi_defer     : std_logic;

signal eim_enabled       : std_logic := '0';
signal nb_z80_in_masked   : t_z80_to_system;


component Clock_Divider
   generic (
        CYCLE_COUNT : integer := 650000 -- Default to 13ms at 50MHz
    );
    port (
       clk: in std_logic; --50mhz fpga clock
       reset: in std_logic;
       clock_out: out std_logic
    );
end component;


BEGIN

    -- Subtype 3 EIM is the sole Newbrain source of FPGA-originated MMU writes.
    MMU_Intf <= eim_mmu_intf;

    -- Keep the original-ROM Newbrain keyboard/COP path inactive until the
    -- NMI handler has completed its MMU restore.  SystemActive is generated
    -- by System_TOP from system_selection = 2 and ToolActive = 0.
    NB_Patched <= '0' when SystemActive = '1' and
                          (OTSigs_in.SYS_SUBTYPE /= "0000" and OTSigs_in.SYS_SUBTYPE /= "0100")
                  else '1';
    NB_HASCPM <= '1' when SystemActive = '1' and
                          (OTSigs_in.SYS_SUBTYPE = "0010" or OTSigs_in.SYS_SUBTYPE = "0011")
                 else '0'; -- CP/M and EIM
    NB_HASEIM <= '1' when SystemActive = '1' and OTSigs_in.SYS_SUBTYPE = "0011" else '0'; -- EIM
    eim_enabled <= NB_HASEIM;

    -- COP, keyboard, and tape only see Z80 port activity while Newbrain owns
    -- the system.  Other record fields remain unchanged for status/memory use.
    process (all)
        variable v_z80_in : t_z80_to_system;
    begin
        v_z80_in := Z80_In;
        if SystemActive = '0' then
            v_z80_in.Z80_IORQ_N := '1';
            v_z80_in.Z80_WR_N   := '1';
            v_z80_in.Z80_RD_N   := '1';
        end if;
        nb_z80_in_masked <= v_z80_in;
    end process;
    
   
    -- CPM Commands

    cpm_npaged_s <= '1' when NB_HASEIM='0' else '0'; --not paged means no EIM

    process (CLK, nRESET, NB_HASCPM)
    begin
      if nRESET = '0' or NB_HASCPM = '0' then
        cpm_get_ready_pls <= '0';
        cpm_do_cmd_pls    <= '0';
        s_cpm_bank_pages  <= (others => (others => '0'));
        s_slot4page       <= (others => '0');
        s_slot7page       <= (others => '0');
      elsif rising_edge(CLK) then
        cpm_get_ready_pls <= '0';
        cpm_do_cmd_pls    <= '0';

        -- OUT (B:$FF),A: B.1 selects the Disc/CPM controller.
        -- B.0 is decoded independently by NB_EIM for subtype 3.
        if Z80_In.Z80_IORQ_N = '0' and Z80_In.Z80_WR_N = '0' and
           Z80_In.Z80_ADDR(7 downto 0) = x"FF" and Z80_In.Z80_ADDR(9) = '1' then
          s_cpm_bank_pages <= MMU_Banks;
          s_slot4page <= MMU_Banks.BANK4;
          s_slot7page <= MMU_Banks.BANK7;        
          if Z80_In.Z80_Data(7) = '1' then
            cpm_get_ready_pls <= '1';
          elsif Z80_In.Z80_Data(5) = '1' then
            cpm_do_cmd_pls <= '1';
          end if;
        end if;
      end if;
    end process;

    
    
     -- Instantiation CPM
     U_NB_CPM : entity work.NB_CPM
      generic map (
        CPM_DISK_START_PAGE     => x"1A"
      )
      port map (
        clk_fpga      => CLK_FPGA,
        nreset        => nRESET,
        get_ready_pls => cpm_get_ready_pls,
        do_cmd_pls    => cpm_do_cmd_pls,
        npaged        => cpm_npaged_s,
        cpm_page      => cpm_page_s,
        cpm_base_addr => cpm_base_addr_s,
        bus_ack_n     => Z80_In.BUS_ACK_N,
        z80_data_raw  => Z80_In_raw.Z80_Data_raw,
        bank_pages    => s_cpm_bank_pages,
        slot4page     => s_slot4page,
        slot7page     => s_slot7page,
        mem_access    => cpm_mem_access_s,
        mem_rd        => cpm_mem_rd_s,
        mem_addr      => cpm_mem_addr_s,
        mem_wdata     => cpm_mem_wdata_s,
        cmd_busy      => cpm_cmd_busy_s,
        cpm_result    => cpm_result_s
      );

    -- EIM is active only for subtype 3 (CP/M + EIM).  It decodes B.0 on
    -- port $FF and manages its own primary and alternate eight-slot sets.
    U_NB_EIM : entity work.NB_EIM
      port map (
        CLK_FPGA   => CLK_FPGA,
        nRESET     => nRESET,
        EIM_ENABLE => eim_enabled,
        Z80_IORQ_N => Z80_In.Z80_IORQ_N,
        Z80_WR_N   => Z80_In.Z80_WR_N,
        Z80_ADDR   => Z80_In.Z80_ADDR,
        Z80_DATA   => Z80_In.Z80_Data,
        Z80_WAIT_N => Z80_Out.Z80_WAIT_N,
        NMI_DEFER  => eim_nmi_defer,
        MMU_INTF   => eim_mmu_intf
      );

    ---------------------------------------------------------------------------
    -- INT 6 = COP (command/interrupt) + PS/2 keyboard + cassette
    ---------------------------------------------------------------------------
    U_COP : entity work.NB_COP
        port map (
            CLK_FPGA           => CLK_FPGA,
            MYCPUCLK           => MYCPUCLK,
            nRESET             => nRESET,
            SystemActive       => SystemActive,
            NB_PATCHED         => NB_PATCHED,
            ADDRin             => ADDRin,
            DATAout            => DATAout,
            Z80_In             => nb_z80_in_masked,
            Z80_In_raw         => Z80_In_raw,
            OTSigs_in          => OTSigs_in,
            COPint             => COPint,
            COPCMD             => COPCMD,
            ps2_rd_req_sig     => ps2_rd_req_sig,
            KB_Stop            => KB_Stop,
            KBintReal          => KBintReal,
            KBDOUT             => KBDOUT,
            nbMemAccess        => nbMemAccess,
            nbMemRD            => nbMemRD,
            cass_addr          => cass_addr,
            cass_page_offset   => cass_page_offset,
            cassette_data_byte => cassette_data_byte,
            onLoading          => onLoading,
            sEjectTape         => sEjectTape,
            IS_CassErr         => IS_CassErr,
            cass_rd_data_flag       => cass_rd_data_flag,
            cass_out_pend_flag   => cass_out_pend_flag
        );

    


    process(all)
        variable v_out : t_ot_sigs_from_system;
    begin
        v_out := C_OT_SIGS_DEFAULT;
        v_out.SYS_SEL := OTSigs_in.SYS_SEL;
        --to get another key from ps/2 keyboard
        v_out.PS2_KEYB_READ := ps2_rd_req_sig;
        -- Memory access arbitration (1 = write, 0 = read on MEM_RD)
        if cpm_mem_access_s = '1' then
            v_out.MEM_Access := '1';
            v_out.MEM_Addr   := cpm_mem_addr_s;
            v_out.MEM_RD     := cpm_mem_rd_s; -- '1' = write, '0' = read            
        elsif nbMemAccess = '1' then
            v_out.MEM_Access := '1';
            v_out.MEM_Addr   := cass_addr;
            v_out.MEM_RD     := nbMemRD;
        end if;
        if sEjectTape='1' then
          v_out.TapeReg(0) := '0'; -- tape finished eject
        end if;    
        v_out.NMI_DEFER := eim_nmi_defer;
        OTSigs_out <= v_out;
    end process;

    Z80_out.isDOut  <=   outputData;
    Z80_out.DataOut <=  cpm_mem_wdata_s when cpm_mem_access_s = '1' and cpm_mem_rd_s = '1' --RAM Write frpm fpga
                   else DATAout; -- IORQ RD from cpu



    Datain <= Z80_In.Z80_Data;
    nIORQin <= Z80_In.Z80_IORQ_N;
    nWRin   <= Z80_In.Z80_WR_N;
    nRDin   <= Z80_In.Z80_RD_N;
    ADDRin  <= Z80_IO_ADDR;
    kbintIN <= OTSigs_in.PS2_BT_Avail;
 --   kbData  <= OTSigs_in.PS2_DATA; --not needed
    MYCPUCLK <= CLK;
    cpu_speed <= to_integer(unsigned(otsigs_in.CPU_SPEED));

    

--    VDRegs_out.Reg1 <= ENABLEREG;
--    VDRegs_out.Reg2 <= VidCTRsig;
--    VDRegs_out.Reg3 <= "0000000"&sVideo9;
--    VDRegs_out.Reg4 <= STADDR;
    --VDRegs_out.Reg5 <=

    process(clk_FPGA, nRESET)
        variable v_VDRegs : t_video_regs;
    begin
        if nRESET = '0' then
            VDRegs_out <= DUMMY_VDREGS;
        elsif rising_edge(clk_FPGA) then
            -- Start with defaults
            v_VDRegs := DUMMY_VDREGS;
            -- Override only the registers you want
            v_VDRegs.Reg1 := ENABLEREG;
            v_VDRegs.Reg2 := VidCTRsig;
            v_VDRegs.Reg3 := "0000000" & sVideo9;
            v_VDRegs.Reg4 := STADDR;
            v_VDRegs.Reg5 := std_logic_vector(OTSigs_in.SYS_SUBTYPE) & std_logic_vector(OTSigs_in.SYS_SEL);
            if cpm_npaged_s='1' then
               v_VDRegs.Reg6 := x"FF"; --not paged
            else 
               v_VDRegs.Reg6 := x"C1"; --todo get this somehow this is page 107 on real NB
                                       --Video Page is second page on alternate NB page registers
            end if;
            -- One and only one assignment to VDRegs_out
            VDRegs_out <= v_VDRegs;
        end if;
    end process;

    CLK20: Clock_Divider
    generic map ( CYCLE_COUNT => 1000000 )
    port map (
        clk => clk_FPGA,
        reset => nReset,
        clock_out => s_20ms_ce   
    );                         

    process (CLK_FPGA, nRESET) -- Driven by the real, hardware global 50MHz clock
    begin
        if nRESET = '0' then
            FRMint <= '0';
            
        elsif rising_edge(CLK_FPGA) then -- Checks 50 million times per second
        
            -- 1. Your override conditions (Check every single 50MHz cycle)
            if (CLRFRM = '0') or (FRMinton = '1') then
                FRMint <= '1';
                
            -- 2. This replaces falling_edge(NB20_clk). 
            -- It only evaluates true once every 20ms!
            elsif s_20ms_ce = '1' then  
                if FRMinton = '0' then
                    FRMint <= '0';         
                end if;
            end if;
            
        end if;
    end process;       


    PROCESS (MYCPUCLK, nRESET) -- was fpga clock 
    BEGIN
        IF nRESET='0' THEN
            INTEN      <= '1';
            NBEN       <= '1';
            CLRKBD     <= '1';
            CLRKBDnxt  <= '1';
            capture     <= '1';
            ENABLEREG   <= (others => '0');
            STADDR      <= (others => '0');
            sVideo9     <= '0';
            sVideo9_pre <= '0';
            VidCTRsig   <= (others => '0');
        ELSIF rising_edge(MYCPUCLK) THEN

            -----------------------------------------------------------------
            -- Port E0
            -----------------------------------------------------------------
            IF NB_Patched='0' THEN --IF NOT PATCHED
                INTEN <= '0';  --ENABLE INTERRUPTS FOR COP AND CLK
                NBEN  <= '0';  --NEWBRAIN IS ENABLED
            ELSIF SystemActive = '1' and nIORQin='0' AND nWRin='0' AND ADDRin=x"E0"   THEN  --only for the patched cdesp newbrain
                INTEN <= DATAIN(0);
                NBEN  <= DATAIN(1);
            END IF;

            -----------------------------------------------------------------
            -- Delay clear signals one clock
            -----------------------------------------------------------------
            IF SystemActive = '1' and nIORQin='1' THEN
                CLRKBD <= CLRKBDnxt;
            END IF;


            CLRKBDnxt <= '1';
            IF SystemActive = '1' and nIORQin='0' AND nRDin='0' AND
               ADDRin=x"06" THEN
                CLRKBDnxt <= '0';
            END IF;

            -----------------------------------------------------------------
            -- Enable register
            -----------------------------------------------------------------
            IF SystemActive = '1' and nIORQin='0' AND nWRin='0' AND ADDRin=x"07" THEN
                NBEN <= '0';
                ENABLEREG <= DATAIN;
            END IF;


            capture <='1';
            -----------------------------------------------------------------
            -- Video registers
            -----------------------------------------------------------------
            IF SystemActive = '1' and nIORQin='0' AND nWRin='0' THEN

                CASE ADDRin IS

                    WHEN x"08" =>
                        sVideo9 <= '1';
                        sVideo9_pre <= '1';                        
                        --STADDR <= DATAIN;
                        STADDR <= STADDR(7)& '1' & STADDR(5 downto 0);--set bit 6 of video start address


                    WHEN x"09" =>
                        sVideo9 <= sVideo9_pre;
                        sVideo9_pre <= '0';
                        STADDR <= DATAIN;
                  

                    WHEN x"0C" |
                         x"0D" |
                         x"0E" |
                         x"0F" =>
                        VidCTRsig <= DATAIN;

                    WHEN OTHERS =>
                        NULL;

                END CASE;

            END IF;

        END IF;
    END PROCESS;

   -- Run RS232 Keyboard Interrupt Management
    process (MYCPUCLK, nRESET) --was MYCPUCLK
    begin
        if nRESET = '0' then
            KBint   <= '1'; --for Patched roms
            KBcount <= (others => '0');           
        elsif rising_edge(MYCPUCLK) then

            --rs232 keyboard support
            if CLRKBD = '0' then  --Patched
                KBint <= '1';
            elsif NB_PATCHED='1' then   --patched version for rs_232 KB support
                KBcount <= KBcount + 1;    
                KBint <= '1';
                if KBcount = "000" then 
                    KBint <= '0';
                end if;               
            end if;            
        end if;
    end process;



    -- kbintIN is the PS/2 keyboard input interrupt low enabled
    -- kbint is for rs232 keyboard input fires every several ms low enabled    
    -- KBintReal is for the original ROM Ps/2 keys translated by fpga
    -- BITS 4-6 SELECTS REGINT,CASSER,CASSIN,KBD INTERRUPT
    -- WHEN BITS 4-6 IS 000=REGINT, 001=CASSERR, 010=CASSIN, 011=KBD, 100=CASSOUT 
    -- if BIT 3 is 1 then we have a keyboard key else regint
    -- if bit 3 is 0 then breaks are allowed
    -- COP status and interrupt vector multiplexer (`COPCTL2`) supporting Keyboard (0x30), Cassette Input (0x20), Cassette Output (0x40), and Regular interrupts (0x00)
	COPCTL2<= '0' & KBD      & '1' & KB_Stop & "00" WHEN nIORQin='0' and nRDin='0' AND ADDRin=x"06" AND kbintin='1'    AND NB_patched='1'                       --3X AND COP80='0' --KEYB iNTERRUPT IN 6 ==3X at bits 4-7 mean kbdint on IN 6
        ELSE  '0' & KBD      & '0' & KB_Stop & "00" WHEN nIORQin='0' and nRDin='0' AND ADDRin=x"06" AND KBint='0'      AND NB_patched='1'                       -- regint if bit 3 is 0 --3X AND COP80='0' --KEYB iNTERRUPT IN 6 ==3X at bits 4-7 mean kbdint on IN 6  
        ELSE  '0' & REGINT   & '0' & KB_Stop & "00" WHEN nIORQin='0' and nRDin='0' AND  ADDRin=x"06" AND KBInt='1'  AND COPCMD=x"80" and NB_patched='1'	        --0X  0 at bits 4-7 means regint IN 6
        ELSE  "00000"              & KB_Stop & "00" WHEN nIORQin='0' and nRDin='0' AND  ADDRin=x"06" AND KBInt='1'  AND COPCMD/=x"80" and NB_patched='1'    -- all others 1x 2x 4x are for cassette control

        ELSE  KBDOUT                                WHEN nIORQin='0' and nRDin='0' AND ADDRin=x"06" AND KBintReal='0'  AND NB_patched='0'  -- Keyboard vector (0x30 range)
        ELSE  '0' & CASSERR  & '1' & KB_Stop & "00" WHEN nIORQin='0' and nRDin='0' AND ADDRin=x"06" AND IS_CassErr='1' and  OTSigs_in.TapeReg(0)='0'   and NB_patched='0'  -- Cassette error vector (0x10) if no tape
        ELSE  '0' & CASSIN   & '0' & KB_Stop & "00" WHEN nIORQin='0' and nRDin='0' AND ADDRin=x"06" AND onLoading='1'    and NB_patched='0'  -- Cassette Input vector (0x20)
        ELSE  '0' & CASSOUT  & '0' & KB_Stop & "00" WHEN nIORQin='0' and nRDin='0' AND ADDRin=x"06" AND cass_out_pend_flag='1'   and NB_patched='0'  -- Cassette Output vector (0x40)
        ELSE  '0' & REGINT   & '0' & KB_Stop & "00" WHEN nIORQin='0' and nRDin='0' AND  ADDRin=x"06" AND NB_patched='0'	        --0X  0 at bits 4-7 means regint IN 6
        ELSE  "00000000";
 

--BRKKEY	EQU 2
--BRKOK	EQU 3	;IF RES ALLOWS BREAK
--TIMER0	EQU 0
--CBRK	EQU 1	;BREAK KEY BIT

    FRMinton <= ENABLEREG(0);
    rtvon    <= ENABLEREG(2);
    RTS      <= ENABLEREG(4);
    TX       <= ENABLEREG(5);

    nINTout <= FRMint and COPINT WHEN INTEN='0' ELSE '1';

    outputData <= '0' WHEN nIORQin='0' and nRDin='0' AND (ADDRin=x"06" OR (ADDRin>=x"14"  and  ADDRin<=x"17") or ADDRin=x"80") -- WE GIVE DATA on ports 6,20,21,22,23 ,128
               ELSE '1';              


--Dataout is not needed if we set PS2_DSn='0' ors the RS232 it is done on toplevel

--COPINTBAR	EQU 7		;COP status bit
--CLKINTBAR	EQU 5		;Frame Clock status bit
--ACINTBAR	EQU 6       ;1 NOT INT
--UPTINTBAR	EQU 4       ;1 NOT INT
--POWTEST	EQU 1       ;0 FOR POWER
--EXTEST	EQU 0       ;1 MEANS 24
    DATAout <= cassette_data_byte      WHEN nIORQin='0' and nRDin='0' AND ADDRin=x"06" AND cass_rd_data_flag='1' -- Cassette data byte
       ELSE   COPCTL2                  WHEN nIORQin='0' and nRDin='0'  AND  ADDRin=x"06"
	   ELSE COPint&'1'&FRMint& "11101" WHEN nIORQin='0' and nRDin='0' AND  ADDRin=x"14"  --IN 20 STATUS REGISTER 9/9/2016
	   ELSE "01011100"                 WHEN nIORQin='0' and nRDin='0' AND  ADDRin=x"15"   --IN 21 on eim
	   ELSE "10000010"                 WHEN nIORQin='0' and nRDin='0' AND  ADDRin=x"16"   --IN 22 on cpm
	   ELSE "00000000"                 WHEN nIORQin='0' and nRDin='0' AND  ADDRin=x"17"   --IN 23 on eim
      -- ELSE std_logic_vector(to_unsigned(MAINCLOCK /(2**cpu_speed), DATAout'length)) WHEN  nIORQin='0' and nRDin='0' AND  ADDRin=x"80" -- READ THE CPU CLOCK BY IN 128,A
         ELSE std_logic_vector(to_unsigned(cpu_speed, DATAout'length)) WHEN  nIORQin='0' and nRDin='0' AND  ADDRin=x"80" -- READ THE CPU CLOCK BY IN 128,A
--cdesp 10/10/2026 return cpu_speed SEE THE CODE FIRST
              --bit 1 is pwrup should be 0 when we are ready
       ELSE  "00000000";
  
   CLRFRM<='0' WHEN nIORQin='0'  AND  ADDRin=x"04"  ELSE '1';

  
--------------------------------------------------------------------------------------------------
    
    -- Map lower 8 bits of Z80 address bus for I/O decoding
    Z80_IO_ADDR <= Z80_In.Z80_ADDR(7 DOWNTO 0);
    
                       
    -- ***************************************************************
    -- ** 1. 74LS138 INPUTS (DEV0-DEV2) - Configurable for Emulation **
    -- ***************************************************************
    
    -- This PROCESS implements the flexible I/O port mapping.
    -- When a specific Z80 I/O address is accessed, we calculate the required BA input 
    -- to activate the desired Y output on the 74LS139.
    
    PROCESS (Z80_In.Z80_IORQ_N, Z80_IO_ADDR)
    BEGIN
        -- Default to unused Y0 (CBA = 000) when not performing an I/O request.
        -- This drives Y0 to active low, which is assumed not to be connected to a peripheral.
        LS139_BA_OUT <= B"00"; --pin 7 unconnected
        ISLS139 <='1';
        IF (Z80_In.Z80_IORQ_N = '0') THEN -- Only calculate if I/O Request is active
            CASE Z80_IO_ADDR IS
                -- Custom Decoding Examples (as per user request)
                WHEN C_LS139_Y1 => 
                    -- OUT (45h, Data) activates Y1 (BA = 01) 
                    LS139_BA_OUT <= B"01";   --pin 6 LAUD_MUX_N select ausio device d7=1 selects AY
                    ISLS139 <='0';
                WHEN C_LS139_Y2 => 
                    -- OUT (40h, Data) activates Y2 (CBA = 010)
                    LS139_BA_OUT <= B"10";   --pin 5 LAUD_CS_N this for sn76489 
                    ISLS139 <='0';
                WHEN C_LS139_Y2_1 => 
                    -- OUT (41h, Data) activates Y2 (CBA = 010)
                    LS139_BA_OUT <= B"10";   --pin 5 LAUD_CS_N this for ay38912 BCDIR=A0=1 BC1=A1=0
                    ISLS139 <='0';
                WHEN C_LS139_Y2_2 => 
                    -- OUT (42h, Data) activates Y2 (CBA = 010)
                    LS139_BA_OUT <= B"10";   --pin 5 LAUD_CS_N this for ay38912 BCDIR=A0=0 BC1=A1=1
                    ISLS139 <='0';
                WHEN C_LS139_Y2_3 => 
                    -- OUT (43h, Data) activates Y2 (CBA = 010)
                    LS139_BA_OUT <= B"10";   --pin 5 LAUD_CS_N this for ay38912 BCDIR=A0=1 BC1=A1=1
                    ISLS139 <='0';

                WHEN C_LS139_Y3_0 => 
                    -- OUT (30h, CMD) activates Y3 (CBA = 011)
                    LS139_BA_OUT <= B"11";   --pin 3 CH376_CS_N
                    ISLS139 <='0';
                WHEN C_LS139_Y3_1 => --NEEDS 2 ADDRESSES
                    -- OUT (31h, Data) activates Y3 (CBA = 011)
                    LS139_BA_OUT <= B"11";   --pin 3 CH376_CS_N
                    ISLS139 <='0';
                WHEN OTHERS => 
                    -- For all other addresses, we default to using the lowest 2 address bits pin 15 unconnected                    
                    LS139_BA_OUT <= B"00";
            END CASE;
        END IF;

    END PROCESS;

 --   io_strobe <= '1' when (Z80_In.Z80_IORQ_N = '0' and (Z80_In.Z80_WR_N = '0' or Z80_In.Z80_RD_N = '0')) 
   --              else '0';
     io_strobe <= '0';

    Z80_Out.DEV2 <= LS139_BA_OUT(1) WHEN (io_strobe = '1' AND ISLS139 = '0') ELSE '0';  --B
    Z80_Out.DEV1 <= LS139_BA_OUT(0) WHEN (io_strobe = '1' AND ISLS139 = '0') ELSE '0';  --A
    
    -- ***************************************************************
    -- ** 2. MMU I/O PORT DECODING (Z80 OUT commands) **
    -- ***************************************************************
       
    -- Port 0: Write Page Mapping Registers (C_MMU_MAP_REG_ADDR = x"00")
    Z80_Out.MMU_nMAP_REG_N <= '0' WHEN (Z80_In.Z80_IORQ_N = '0' AND Z80_In.Z80_WR_N = '0' AND Z80_IO_ADDR = C_MMU_MAP_REG_ADDR) 
                      ELSE '1';
    -- Port 0: Read Page Mapping Registers (C_MMU_MAP_REG_ADDR = x"00")
    Z80_Out.MMU_nMAP_RD_N <= '0' WHEN (Z80_In.Z80_IORQ_N = '0'  AND Z80_In.Z80_RD_N = '0' AND Z80_IO_ADDR = C_MMU_MAP_REG_ADDR) 
                      ELSE '1';

                      
    -- Port 1: Set Read-Only Protection (C_MMU_SET_RO_ADDR = x"01")
    Z80_Out.MMU_nSET_RO_N  <= '0' WHEN (Z80_In.Z80_IORQ_N = '0' AND Z80_In.Z80_WR_N = '0' AND Z80_IO_ADDR = x"02") and NB_Patched='1'
                      ELSE '1';
                      
    -- Port 2: Set Read/Write Protection (C_MMU_SET_RW_ADDR = x"02")
    Z80_Out.MMU_nSET_RW_N  <= '0' WHEN (Z80_In.Z80_IORQ_N = '0' AND Z80_In.Z80_WR_N = '0' AND Z80_IO_ADDR = x"02") and NB_Patched='1'
                      ELSE '1';
                      
    -- Z80 Clock Selection Register Write Strobe Generation
    -- This signal is active low when the Z80 reads/writes  to the I/O port (nIORQ=0)
    -- whose address matches the CLK_SEL_PORT_ADDR (x"80").
    Z80_Out.CLK_SEL_RG_N    <= '0' when (Z80_In.Z80_IORQ_N = '0' and Z80_IO_ADDR(7 downto 0) = CLK_SEL_PORT_ADDR) and NB_Patched='1'
                   else '1';

    Z80_Out.UART_CS_N       <= '0' when (Z80_In.Z80_IORQ_N = '0' and  Z80_IO_ADDR(7 downto 3) = UART_PORT_BASE(7 downto 3))  and NB_Patched='1'
                  else '1';

--newbrain only read until we change the 8000 rom
    Z80_Out.PS2_DS_N        <= '0' when (Z80_In.Z80_IORQ_N = '0' AND Z80_In.Z80_RD_N = '0' and Z80_IO_ADDR = C_PS2_PORT_ADDR  ) and NB_Patched='1'
                  else '1';

    Z80_Out.VD_DS_N         <= '0' when (Z80_In.Z80_IORQ_N = '0' and Z80_IO_ADDR = C_VD_PORT_ADDR) and NB_Patched='1'
                  else '1';

    Z80_Out.I2C_CS_N        <= '0' when (Z80_In.Z80_IORQ_N = '0' and Z80_IO_ADDR(7 downto 3) =  C_I2C_PORT_ADDR_BASE(7 downto 3)) and NB_Patched='1'
                  else '1';

    Z80_Out.SYS_CS_N        <= '0' when (Z80_In.Z80_IORQ_N = '0' and Z80_IO_ADDR = C_SYS_PORT_ADDR) and NB_Patched='1'
                  else '1';

    -- ***************************************************************
    -- ** 3. WAIT STATE GENERATION **
    -- ***************************************************************
    
    -- Placeholder: For the moment, assert Z80_WAIT_N high (no wait states)
  --  internal_wait_n <= '1';
    
  --  Z80_Out.Z80_WAIT_N <= internal_wait_n;
    Z80_Out.Z80_BUSREQ_N <= '1';


    -- ***************************************************************
    -- ** 4. INTERRUPT MANAGEMENT **
    -- ***************************************************************
    
    -- interrupt 
    Z80_Out.Z80_INT_N <= Z80_In.INT_REQ_N and nINTout;
    
END behavioral;