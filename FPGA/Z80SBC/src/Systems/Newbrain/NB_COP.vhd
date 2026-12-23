LIBRARY ieee;
USE ieee.std_logic_1164.all;
USE IEEE.NUMERIC_STD.ALL;
use ieee.std_logic_unsigned.all;
USE work.defs_pkg.ALL;

ENTITY NB_COP IS
    PORT (
        CLK_FPGA            : IN  std_logic;
        MYCPUCLK            : IN  std_logic;
        nRESET              : IN  std_logic;
        SystemActive        : IN  std_logic;
        NB_PATCHED          : IN  std_logic;
        ADDRin              : IN  std_logic_vector(7 downto 0);
        DATAout             : IN  std_logic_vector(7 downto 0);
        Z80_In              : IN  t_z80_to_system;
        Z80_In_raw          : IN  t_z80_to_sys_raw;
        OTSigs_in           : IN  t_ot_sigs_to_system;
        -- COP
        COPint              : OUT std_logic := '1';
        COPCMD              : OUT std_logic_vector(7 downto 0);
        -- keyboard (NB_COP_KBD)
        ps2_rd_req_sig      : OUT std_logic;
        KB_Stop             : OUT std_logic;
        KBintReal           : OUT std_logic;
        KBDOUT              : OUT std_logic_vector(7 downto 0);
        -- tape (NB_COP_TAPE)
        nbMemAccess         : OUT std_logic;
        nbMemRD             : OUT std_logic;
        cass_addr           : OUT std_logic_vector(19 downto 0);
        cass_page_offset    : OUT unsigned(19 downto 0);
        cassette_data_byte  : OUT std_logic_vector(7 downto 0);
        onLoading           : OUT std_logic;
        sEjectTape          : OUT std_logic;
        IS_CassErr          : OUT std_logic;
        cass_rd_data_flag        : OUT std_logic;
        cass_out_pend_flag    : OUT std_logic
    );
END NB_COP;

ARCHITECTURE behavioral OF NB_COP IS

signal DATAin       :std_logic_vector(8-1 downto 0);
signal nIORQin      : STD_LOGIC; 
signal nWRin        : std_logic;
signal nRDin        : std_logic;


-- signals moved from the top level (COP command / clear logic)
signal COPCTL      : std_logic_vector(8-1 downto 0);
signal CLRCOP      : std_logic := '1';
signal CLRCOPnxt   : std_logic := '1';
signal COPcount    : std_logic_vector(7 DOWNTO 0);      -- counter to receive bytes for cop (lcd)

-- tape <-> COP handshake
signal sBlockEnd   : std_logic := '0';
signal s_onLoading : std_logic := '0';

signal s_13ms_ce : std_logic;


--WHEN BITS 4-6 IS 000=REGINT, 001=CASSERR, 010=CASSIN, 011=KBD, 100=CASSOUT 
constant REGINT  : std_logic_vector(2 downto 0) := "000";
constant CASSERR : std_logic_vector(2 downto 0) := "001";
constant CASSIN  : std_logic_vector(2 downto 0) := "010";
constant KBD     : std_logic_vector(2 downto 0) := "011";
constant CASSOUT : std_logic_vector(2 downto 0) := "100";

constant COP_CASSCOM : std_logic_vector(7 downto 0) := x"80";
constant COP_PASSCOM : std_logic_vector(7 downto 0) := x"90";
constant COP_DISPCOM : std_logic_vector(7 downto 0) := x"A0";
constant COP_TIMCOM  : std_logic_vector(7 downto 0) := x"B0";
constant COP_PDNCOM  : std_logic_vector(7 downto 0) := x"C0";
constant COP_NULLCOM : std_logic_vector(7 downto 0) := x"D0";
constant COP_RESCOM  : std_logic_vector(7 downto 0) := x"F0";

type dispbuff_array_t is array (0 to 17) of std_logic_vector(7 downto 0);

signal dispbuff     : dispbuff_array_t := (others => (others => '0'));
signal dispbuff_idx : integer range 0 to 17 := 0;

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
    Datain <= Z80_In.Z80_Data;
    nIORQin <= Z80_In.Z80_IORQ_N;
    nWRin   <= Z80_In.Z80_WR_N;
    nRDin   <= Z80_In.Z80_RD_N;


    onLoading <= s_onLoading;

    U_KBD : entity work.NB_COP_KBD
        port map (
            CLK_FPGA        => CLK_FPGA,
            MYCPUCLK        => MYCPUCLK,
            nRESET          => nRESET,
            SystemActive    => SystemActive,
            NB_PATCHED      => NB_PATCHED,
            nIORQin         => nIORQin,
            nRDin           => nRDin,
            ADDRin          => ADDRin,
            OTSigs_in       => OTSigs_in,
            ps2_rd_req_sig  => ps2_rd_req_sig,
            KB_Stop         => KB_Stop,
            KBintReal       => KBintReal,
            KBDOUT          => KBDOUT
        );

    U_TAPE : entity work.NB_COP_TAPE
        port map (
            CLK_FPGA           => CLK_FPGA,
            nRESET             => nRESET,
            ADDRin             => ADDRin,
            DATAout            => DATAout,
            COPCMD             => COPCMD,
            Z80_In             => Z80_In,
            Z80_In_raw         => Z80_In_raw,
            OTSigs_in          => OTSigs_in,
            nbMemAccess        => nbMemAccess,
            nbMemRD            => nbMemRD,
            cass_addr          => cass_addr,
            cass_page_offset   => cass_page_offset,
            cassette_data_byte => cassette_data_byte,
            onLoading          => s_onLoading,
            sBlockEnd          => sBlockEnd,
            sEjectTape         => sEjectTape,
            IS_CassErr         => IS_CassErr,
            cass_rd_data_flag       => cass_rd_data_flag,
            cass_out_pend_flag   => cass_out_pend_flag
        );

    CLK13: Clock_Divider
    generic map ( CYCLE_COUNT => 650000 )
    port map (
        clk => clk_FPGA,
        reset => nReset,
        clock_out => s_13ms_ce  
    );        

    process (CLK_FPGA, nRESET) -- Driven by the real, hardware global 50MHz clock
    begin
        if nRESET = '0' then
            COPint <= '0';
            
        elsif rising_edge(CLK_FPGA) then -- Checks 50 million times per second
        
            -- 1. Your override conditions (Check every single 50MHz cycle)
            if CLRCOP = '0' then
                COPint <= '1';
            -- 2. This replaces falling_edge(NB13_clk). 
            -- It only evaluates true once every 20ms!
            elsif s_13ms_ce = '1' then  
                COPint <= '0';
            end if;            
        end if;
    end process;      

   PROCESS (CLK_FPGA, nRESET) -- was cpu clock 
    BEGIN
        IF nRESET='0' THEN
            CLRCOP     <= '1';
            CLRCOPnxt  <= '1';
            COPCMD     <= COP_NULLCOM;            
            COPcount   <= x"00";
            dispbuff     <= (others => (others => '0'));
            dispbuff_idx <= 0;
            COPCTL      <= x"00";
        ELSIF rising_edge(CLK_FPGA) THEN

            -----------------------------------------------------------------
            -- Delay clear signals one clock
            -----------------------------------------------------------------
            IF nIORQin='1' THEN
                CLRCOP <= CLRCOPnxt;
            END IF;

            CLRCOPnxt <= '1';

            IF nIORQin='0' AND nWRin='0' AND
               ADDRin=x"06" AND DATAIN=x"D0" THEN
                CLRCOPnxt <= '0';
            END IF;

            -----------------------------------------------------------------
            -- COP command register
            -----------------------------------------------------------------
            IF nIORQin='0' AND nWRin='0' AND ADDRin=x"06" THEN

                if (COPCMD and x"F0") = COP_CASSCOM THEN --ALL 8X COMMANDS
                   IF (COPCMD and x"0F") =  x"0C" THEN 
                        --LOAD
                   END IF;
                   IF (COPCMD and x"0F") =  x"08" THEN 
                        --SAVE 
                        COPcount <= x"01"; -- it will send 1 byte to be saved
                   END IF;
                END IF;

                IF COPCMD= COP_CASSCOM THEN
                    
                END IF;


                IF COPCMD= COP_DISPCOM THEN
                    COPcount <= x"12";
                    --VF DISPLAY
                    --18 BYTES TRANSFER FIRST 2 DISCARD THEN 16 FOR LCD
                END IF;

                IF COPCMD= COP_NULLCOM THEN

                END IF;

                IF COPCMD= COP_PASSCOM THEN

                END IF;

                IF COPCMD= COP_PDNCOM THEN
                    --POWER DOWN
                END IF;

                IF COPCMD= COP_RESCOM THEN

                END IF;

                IF COPCMD= COP_TIMCOM THEN
                    --6 BYTES TRANSFER 2 MIDDLE ARE THE TIMBUFF
                     COPcount <= x"06";
                END IF;

                IF COPCMD= COP_PASSCOM THEN

                END IF;


                IF  COPcount>0 THEN
                    if COPCMD= COP_DISPCOM then
                      dispbuff(dispbuff_idx) <= DATAIN;
                      dispbuff_idx <= dispbuff_idx + 1;
                    end if;
                    COPcount <= COPcount - 1;
                ELSE
                    COPcount <= (OTHERS=>'0');
                    dispbuff_idx <= 0;
                END IF;

                IF COPcount=0 then --and DATAIN /= COP_NULLCOM THEN
                    COPCMD <= DATAIN;
                END IF;

                IF COPCMD/=COP_DISPCOM AND COPCMD/=COP_TIMCOM THEN
                    COPCTL <= DATAIN;
                END IF;

            END IF;
            
            if s_onLoading='0' and sBlockEnd='1' then
              COPCMD <= COP_NULLCOM;
            end if;

        END IF;
    END PROCESS;

END behavioral;