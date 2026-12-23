library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.defs_pkg.all;
use work.VD_types_pkg.all;

entity System_TOP is
    Port (
        CLK_FPGA        : in  std_logic;
        CLK_Z80         : in  std_logic;
        nRESET          : in  std_logic;

        Z80_In_raw      : in  t_z80_to_sys_raw;

        -- Record Interfaces to Z80 / Top level
        Z80_In          : in  t_z80_to_system;
        Z80_Out         : out t_system_to_z80;
        OTSigs_in       : in  t_ot_sigs_to_system;
        OTSigs_out      : out t_ot_sigs_from_system;

        -- Video Stream Interfaces
        V_IN            : in  video_bus_in;
        V_OUT           : out video_bus_out;

        -- Shared VRAM Interfaces
        VRAM_DATA       : in  std_logic_vector(7 downto 0);
        VRAM_ADDR       : out std_logic_vector(15 downto 0);

        -- MMU interface to set pages in banks
        MMU_INTF        : out t_mmu_intf; 

        -- MMU Banks info
        MMU_Banks       : in t_mmu_banks
    );
end System_TOP;

architecture Structural of System_TOP is

    -- Active System Decoding Flags
    signal boot_active : std_logic;
    signal spec_active : std_logic;
    signal atla_active : std_logic;
    signal newb_active : std_logic;
    signal amst_active : std_logic;
   
    -- Bootloader (System 0) Signals
    signal boot_z80_out   : t_system_to_z80;
    signal boot_ot_out    : t_ot_sigs_from_system;
    signal boot_v_out     : video_bus_out;
    signal boot_vram_addr : std_logic_vector(15 downto 0);
    signal boot_MMU_INTF  : t_mmu_intf;

    -- Spectrum (System 1) Signals
    signal spec_z80_out   : t_system_to_z80;
    signal spec_ot_out    : t_ot_sigs_from_system;
    signal spec_v_out     : video_bus_out;
    signal spec_vram_addr : std_logic_vector(15 downto 0);
    signal spec_MMU_INTF  : t_mmu_intf;

    -- Atlas (System 2) Signals
    signal atla_z80_out   : t_system_to_z80;
    signal atla_ot_out    : t_ot_sigs_from_system;
    signal atla_v_out     : video_bus_out;
    signal atla_vram_addr : std_logic_vector(15 downto 0);
    signal atla_MMU_INTF  : t_mmu_intf;

    -- Newbrain (System 3) Signals
    signal newb_z80_out   : t_system_to_z80;
    signal newb_ot_out    : t_ot_sigs_from_system;
    signal newb_v_out     : video_bus_out;
    signal newb_vram_addr : std_logic_vector(15 downto 0);
    signal newb_MMU_INTF  : t_mmu_intf;

    -- Amstrad (System 4) Signals
    signal amst_z80_out   : t_system_to_z80;
    signal amst_ot_out    : t_ot_sigs_from_system;
    signal amst_v_out     : video_bus_out;
    signal amst_vram_addr : std_logic_vector(15 downto 0);
    signal amst_MMU_INTF  : t_mmu_intf;


--video
    signal video_selection : unsigned(3 downto 0) := (others => '0');
  --  signal reg_video_sel_n  : std_logic;
    signal VD_DSn           : std_logic; --for video registers

    --System select
    signal SYS_CSn          : std_logic; -- system select 
    signal reg_system_sel_n : std_logic; --register for system selection
    signal system_selection : unsigned(3 downto 0) := (others => '0');  --Main System
    signal system_subtype   : unsigned(3 downto 0) := (others => '0');  --System Variation
    signal SVD_sys_subtype   : unsigned(3 downto 0) := (others => '0');  --System Variation

    signal sAmstradEN       : std_logic :='0'; --active high 
    signal sAmstradTry      : std_logic :='0'; --active high this go high to signal we want to set amstrad sys
    signal amstrad_booted_flag : std_logic :='0'; --active high

-- Save REGS
signal RegSave : std_logic := '0';
signal RegOut : std_logic_vector(7 downto 0) := x"00";
signal Reg1   : std_logic_vector(7 downto 0) := x"00";
signal Reg2   : std_logic_vector(7 downto 0) := x"00";
signal Reg3   : std_logic_vector(7 downto 0) := x"00";
signal Reg4   : std_logic_vector(7 downto 0) := x"00";
signal Reg5   : std_logic_vector(7 downto 0) := x"00";
signal Reg6   : std_logic_vector(7 downto 0) := x"00";
signal Reg8   : std_logic_vector(7 downto 0) := x"00";
signal Reg7   : std_logic_vector(7 downto 0) := x"00";
signal Reg9   : std_logic_vector(7 downto 0) := x"00";
signal Reg10   : std_logic_vector(7 downto 0) := x"00";
signal Reg11   : std_logic_vector(7 downto 0) := x"00";
signal Reg12   : std_logic_vector(7 downto 0) := x"00";
signal Reg13   : std_logic_vector(7 downto 0) := x"00";
signal Reg14   : std_logic_vector(7 downto 0) := x"00";

SIGNAL Z80_IO_ADDR      : STD_LOGIC_VECTOR(7 DOWNTO 0);

begin

    ------------------------------------------------------------------
    -- 1. System Active Activity Flag Decoder
    ------------------------------------------------------------------
    boot_active <= '1' when system_selection = 0 else '0';
    atla_active <= '1' when system_selection = 1 else '0';
    -- Keep Newbrain inactive for the complete tool-NMI transaction.  The
    -- tool program may restore system 2/subtype 3 before the NMI handler has
    -- finished restoring the MMU context.
    newb_active <= '1' when system_selection = 2 and OTSigs_in.ToolActive = '0' else '0';
    spec_active <= '1' when system_selection = 3 else '0';  
    amst_active <= '1' when system_selection = 4 else '0';

    ------------------------------------------------------------------
    -- 2. Instantiate All Sub-Systems
    ------------------------------------------------------------------
    -- System 0: Bootloader
    u_Bootloader : entity work.Bootloader_Top
        port map (
            CLK_FPGA     => CLK_FPGA,
            CLK          => CLK_Z80,
            nRESET       => nRESET,
            SystemActive => boot_active,
            Z80_In_raw   => Z80_In_raw,    
            Z80_In       => Z80_In,
            Z80_Out      => boot_z80_out,
            OTSigs_in    => OTSigs_in,
            OTSigs_out   => boot_ot_out,
            V_IN         => V_IN,
            V_OUT        => boot_v_out,
            VRAM_DATA    => VRAM_DATA,
            VRAM_ADDR    => boot_vram_addr,
            MMU_INTF     => boot_MMU_INTF,
            MMU_Banks    => MMU_Banks
        );

 
    -- System 1: Atlas
    u_Atlas : entity work.Atlas_TOP
        port map (
            CLK_FPGA     => CLK_FPGA,
            CLK          => CLK_Z80,
            nRESET       => nRESET,
            SystemActive => atla_active,
            Z80_In_raw   => Z80_In_raw,
            Z80_In       => Z80_In,
            Z80_Out      => atla_z80_out,
            OTSigs_in    => OTSigs_in,
            OTSigs_out   => atla_ot_out,
            V_IN         => V_IN,
            V_OUT        => atla_v_out,
            VRAM_DATA    => VRAM_DATA,
            VRAM_ADDR    => atla_vram_addr,
            MMU_INTF     => atla_MMU_INTF,
            MMU_Banks    => MMU_Banks
        );

    -- System 2: Newbrain
    u_Newbrain : entity work.Newbrain_TOP
        port map (
            CLK_FPGA     => CLK_FPGA,
            CLK          => CLK_Z80,
            nRESET       => nRESET,
            SystemActive => newb_active,
            Z80_In_raw   => Z80_In_raw,
            Z80_In       => Z80_In,
            Z80_Out      => newb_z80_out,
            OTSigs_in    => OTSigs_in,
            OTSigs_out   => newb_ot_out,
            V_IN         => V_IN,
            V_OUT        => newb_v_out,
            VRAM_DATA    => VRAM_DATA,
            VRAM_ADDR    => newb_vram_addr,
            MMU_INTF     => newb_MMU_INTF,
            MMU_Banks    => MMU_Banks
        );


   -- System 3: ZX Spectrum
    u_Spectrum : entity work.Spectrum_TOP
        port map (
            CLK_FPGA     => CLK_FPGA,
            CLK          => CLK_Z80,
            nRESET       => nRESET,
            SystemActive => spec_active,
            Z80_In_raw   => Z80_In_raw,
            Z80_In       => Z80_In,
            Z80_Out      => spec_z80_out,
            OTSigs_in    => OTSigs_in,
            OTSigs_out   => spec_ot_out,
            V_IN         => V_IN,
            V_OUT        => spec_v_out,
            VRAM_DATA    => VRAM_DATA,
            VRAM_ADDR    => spec_vram_addr,
            MMU_INTF     => spec_MMU_INTF,
            MMU_Banks    => MMU_Banks
        );

    -- System 4: Amstrad CPC
    u_Amstrad : entity work.Amstrad_TOP
        port map (
            CLK_FPGA     => CLK_FPGA,
            CLK          => CLK_Z80,
            nRESET       => nRESET,
            SystemActive => amst_active,
            Z80_In_raw   => Z80_In_raw,
            Z80_In       => Z80_In,
            Z80_Out      => amst_z80_out,
            OTSigs_in    => OTSigs_in,
            OTSigs_out   => amst_ot_out,
            V_IN         => V_IN,
            V_OUT        => amst_v_out,
            VRAM_DATA    => VRAM_DATA,
            VRAM_ADDR    => amst_vram_addr,
            MMU_INTF     => amst_MMU_INTF,
            MMU_Banks    => MMU_Banks
        );

    ------------------------------------------------------------------
    -- 3. Output Multiplexer (Driven by OTSigs_in.SYS_SEL)
    ------------------------------------------------------------------
    process(system_selection, video_selection, system_subtype, regsave, OTSigs_in, Z80_in, RegOut,
            boot_z80_out, boot_ot_out, boot_v_out, boot_vram_addr, boot_mmu_intf,
            atla_z80_out, atla_ot_out, atla_v_out, atla_vram_addr, atla_mmu_intf,
            newb_z80_out, newb_ot_out, newb_v_out, newb_vram_addr, newb_mmu_intf,
            spec_z80_out, spec_ot_out, spec_v_out, spec_vram_addr, spec_mmu_intf,
            amst_z80_out, amst_ot_out, amst_v_out, amst_vram_addr, amst_mmu_intf )     
    begin
        case to_integer(unsigned(system_selection)) is
            when 0 =>
                Z80_Out    <= boot_z80_out;
                OTSigs_out <= boot_ot_out;
                MMU_INTF   <= boot_MMU_INTF; 

            when 1 =>
                Z80_Out    <= atla_z80_out;
                OTSigs_out <= atla_ot_out;
                MMU_INTF   <= atla_MMU_INTF; 

            when 2 =>
                Z80_Out    <= newb_z80_out;
                OTSigs_out <= newb_ot_out;
                MMU_INTF   <= newb_MMU_INTF; 

            when 3 =>
                Z80_Out    <= spec_z80_out;
                OTSigs_out <= spec_ot_out;
                MMU_INTF   <= spec_MMU_INTF; 

            when 4 =>
                Z80_Out    <= amst_z80_out;
                OTSigs_out <= amst_ot_out;
                MMU_INTF   <= amst_MMU_INTF;     

            when others =>
                Z80_Out    <= boot_z80_out;
                OTSigs_out <= boot_ot_out;
                MMU_INTF   <= boot_MMU_INTF; 
        end case;

       case to_integer(unsigned(video_selection)) is
            when 0 =>
                V_OUT      <= boot_v_out;
                VRAM_ADDR  <= boot_vram_addr;

            when 1 =>
                V_OUT      <= atla_v_out;
                VRAM_ADDR  <= atla_vram_addr;

            when 2 =>
                V_OUT      <= newb_v_out;
                VRAM_ADDR  <= newb_vram_addr;

            when 3 =>
                V_OUT      <= spec_v_out;
                VRAM_ADDR  <= spec_vram_addr;

            when 4 =>
                V_OUT      <= amst_v_out;
                VRAM_ADDR  <= amst_vram_addr;

            when others =>
                V_OUT      <= boot_v_out;
                VRAM_ADDR  <= boot_vram_addr;
        end case;
       
        OTSigs_out.SYS_SEL <= std_logic_vector(system_selection);
        OTSigs_out.SYS_SUBTYPE <= system_subtype;

        if amst_ot_out.LDIntceptAct='1' or spec_ot_out.LDIntceptAct='1' or newb_ot_out.LDIntceptAct='1' or atla_ot_out.LDIntceptAct='1' or boot_ot_out.LDIntceptAct='1' then
          OTSigs_out.LDIntceptAct <= '1';
        else
          OTSigs_out.LDIntceptAct <= '0'; 
        end if;

        if RegSave='1' and OTSigs_in.ToolActive='1' and Z80_In.Z80_RD_N='0' then -- only on nmi
            Z80_out.isDOut  <= '0'; 
            Z80_out.DataOut <= RegOut;
        end if;

    end process;




    --================================================
    -- system selection and video selection
    --================================================
    

    -- Video register from z80 is active
    --reg_video_sel_n <= '0' when (VD_DSn = '0' and LWR_N = '0') else  '1';
    reg_system_sel_n <= '0' when ( Z80_Out.SYS_CS_N = '0' and Z80_in.Z80_WR_N = '0') else  '1';

    process(CLK_FPGA, nRESET)
    begin
        if nRESET = '0' then
            video_selection     <= "0000";
            system_selection    <= "0000";
            system_subtype      <= "0000";
            SVD_sys_subtype     <= "0000";
            sAmstradTry         <= '0';
            amstrad_booted_flag <= '0';
        elsif rising_edge(CLK_FPGA) then
            if reg_system_sel_n = '0' then
                -- Standard path for all non-Amstrad systems OR Amstrad after its first boot
                if Z80_In.Z80_Data(3 downto 0) /= "0100" or amstrad_booted_flag = '1' then  
                    system_selection <= unsigned(Z80_In.Z80_Data(3 downto 0));  
                    
                    -- High nibble rule: 
                    -- If high nibble is NOT 1111, update video to match system.
                    -- If high nibble is 1111 (e.g. loading), keep the original screen/video.
                    if Z80_In.Z80_Data(7 downto 4) /= "1111" then 
                        video_selection <= unsigned(Z80_In.Z80_Data(3 downto 0));
                        system_subtype <= unsigned(Z80_In.Z80_Data(7 downto 4));
                    end if;
                    
                    sAmstradTry <= '0';
                else 
                    -- First-time Amstrad selection: arm the trigger for the first OUT
                    sAmstradTry <= '1';
                    
                    -- High nibble check for initial selection if needed
                    if Z80_In.Z80_Data(7 downto 4) /= "1111" then
                        video_selection <= "0100";                        
                        SVD_sys_subtype <= unsigned(Z80_In.Z80_Data(7 downto 4)); --save subtype to be used later
                    end if;
                end if;
                
            -- When Amstrad is armed for its very first boot, wait for the first OUT at x"7F89"
            elsif system_selection = 0 and sAmstradTry = '1' then
                if Z80_in.Z80_IORQ_N = '0' and Z80_in.Z80_WR_N = '0' and Z80_In.Z80_ADDR = x"7F89" then
                    system_selection    <= "0100";
                    video_selection <= "0100";    
                    system_subtype <= SVD_sys_subtype;                
                    amstrad_booted_flag <= '1'; -- Mark that the first-time boot sequence is complete                    
                    sAmstradTry <= '0'; 
                end if;
            end if;            
        end if;
    end process;


-- global ports

       -- Map lower 8 bits of Z80 address bus for I/O decoding
    Z80_IO_ADDR <= Z80_In.Z80_ADDR(7 DOWNTO 0);

   --FOR SAVING REGISTERS ON NMI so 
    RegSave <= '1' when (Z80_In.Z80_IORQ_N = '0' and Z80_IO_ADDR >= x"E6" and Z80_IO_ADDR <= x"F5") else '0'; -- registers

    PROCESS (CLK_FPGA)
    BEGIN
        IF rising_edge(CLK_FPGA) THEN
            IF (Z80_In.Z80_IORQ_N = '0' and Z80_In.Z80_WR_N = '0') THEN
                CASE Z80_IO_ADDR IS
                    WHEN x"E6"  => Reg1 <= Z80_In.Z80_Data;
                    WHEN x"E7"  => Reg2 <= Z80_In.Z80_Data;
                    WHEN x"E8"  => Reg3 <= Z80_In.Z80_Data;
                    WHEN x"E9"  => Reg4 <= Z80_In.Z80_Data;
                    WHEN x"EA"  => Reg5 <= Z80_In.Z80_Data;
                    WHEN x"EB"  => Reg6 <= Z80_In.Z80_Data;
                    WHEN x"EC"  => Reg7 <= Z80_In.Z80_Data;
                    WHEN x"ED"  => Reg8 <= Z80_In.Z80_Data;
                    WHEN x"F0"  => Reg9 <= Z80_In.Z80_Data;
                    WHEN x"F1"  => Reg10 <= Z80_In.Z80_Data;
                    WHEN x"F2"  => Reg11 <= Z80_In.Z80_Data;
                    WHEN x"F3"  => Reg12 <= Z80_In.Z80_Data;
                    WHEN x"F4"  => Reg13 <= Z80_In.Z80_Data;
                    WHEN x"F5"  => Reg14 <= Z80_In.Z80_Data;
                    WHEN OTHERS => NULL;
                END CASE;
            END IF;
        END IF;
    END PROCESS;

    PROCESS (Z80_IO_ADDR, Reg1, Reg2, Reg3, Reg4, Reg5, Reg6, Reg7, Reg8, OTSigs_in.Z80_SP, Reg9, Reg10, Reg11, Reg12, Reg13, Reg14 )
    BEGIN
        RegOut <= (OTHERS => '0');
        CASE Z80_IO_ADDR IS
            WHEN x"E6"  => RegOut <= Reg1;
            WHEN x"E7"  => RegOut <= Reg2;
            WHEN x"E8"  => RegOut <= Reg3;
            WHEN x"E9"  => RegOut <= Reg4;
            WHEN x"EA"  => RegOut <= Reg5;
            WHEN x"EB"  => RegOut <= Reg6;
            WHEN x"EC"  => RegOut <= Reg7;
            WHEN x"ED"  => RegOut <= Reg8;
            WHEN x"EE"  => RegOut <= OTSigs_in.Z80_SP(15 downto 8);
            WHEN x"EF"  => RegOut <= OTSigs_in.Z80_SP(7 downto 0);
            WHEN x"F0"  => RegOut <= Reg9;
            WHEN x"F1"  => RegOut <= Reg10;
            WHEN x"F2"  => RegOut <= Reg11;
            WHEN x"F3"  => RegOut <= Reg12;
            WHEN x"F4"  => RegOut <= Reg13;
            WHEN x"F5"  => RegOut <= Reg14;
            WHEN OTHERS => NULL;
        END CASE;
    END PROCESS;


end architecture Structural;