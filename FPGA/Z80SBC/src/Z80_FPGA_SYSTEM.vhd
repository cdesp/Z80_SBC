library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
USE work.defs_pkg.ALL; -- Import  I/O address constants
USE work.VD_types_pkg.ALL; 


-- Define the main component that interfaces with the physical pins on the PCB.
-- All signals are defined in the 3.3V logic domain (indicated by the 'L_' prefix)
-- where they connect to the FPGA's I/O pins.

entity Z80_FPGA_SYSTEM is 
    port (
        -- Global Clock/Reset (Mandatory inputs for the Clock_Manager and general FPGA operation)
        CLK_IN              : in  std_logic;                                   -- Main FPGA Clock (e.g., 50MHz ) E2

        -- J10 CONNECTOR 40 PIN (Z80 Bus, MMU Outputs, UART)
        TXD                 : out  std_logic;                                  -- P40 Data from FPGA to FT232(24) J11
        RXD                 : in std_logic;                                    -- P38 Data from FT232(25) to FPGA F7
        LRAMEN3_N           : out std_logic;                                   -- P36 1MB SRAM IC J8 (MMU nCE0)
        EA19                : out std_logic;                                   -- P34 EXTENDED ADDR BUS L9 (MMU Output)
        EA18                : out std_logic;                                   -- P32 EXTENDED ADDR BUS L10 (MMU Output)
        EA17                : out std_logic;                                   -- P30 EXTENDED ADDR BUS L7 (MMU Output)
        EA16                : out std_logic;                                   -- P28 EXTENDED ADDR BUS K7 (MMU Output)
        EA15                : out std_logic;                                   -- P26 EXTENDED ADDR BUS H1 (MMU Output)
        LRAMEN2_N           : out std_logic;                                   -- P24 512KB FLASH RAM IC G4 (MMU nCE1)
        EA14                : out std_logic;                                   -- P22 EXTENDED ADDR BUS J1 (MMU Output)
        EA13                : out std_logic;                                   -- P20 EXTENDED ADDR BUS E3 (MMU Output)
        LA0                 : inout std_logic;                                 -- P18 Z80 ADDR BUS E1
        LA1                 : inout std_logic;                                 -- P16 Z80 ADDR BUS F2
        LA2                 : inout std_logic;                                 -- P12 Z80 ADDR BUS B2
        LA3                 : inout std_logic;                                 -- P10 Z80 ADDR BUS L4
        LA4                 : inout std_logic;                                 -- P8 Z80 ADDR BUS G2
        LA5                 : inout std_logic;                                 -- P6 Z80 ADDR BUS J4
        LA6                 : inout std_logic;                                 -- P4 Z80 ADDR BUS L2
        LA7                 : inout std_logic;                                 -- P2 Z80 ADDR BUS K1

        CTS_N               : inout std_logic;                                 -- P39 CTS from FPGA to FT232(RTS 22) J10
        DEV2                : out std_logic;                                   -- P37 DEVICE SEL 2 (74LS139 B) F6
        DEV1                : out std_logic;                                   -- P35 DEVICE SEL 1 (74LS139 A) K8
        LD0                 : inout std_logic;                                 -- P33 Z80 DATA BUS K9
        LD1                 : inout std_logic;                                 -- P31 Z80 DATA BUS K10
        LD2                 : inout std_logic;                                 -- P29 Z80 DATA BUS L8
        LD3                 : inout std_logic;                                 -- P27 Z80 DATA BUS J7
        LD4                 : inout std_logic;                                 -- P25 Z80 DATA BUS H2
        LD5                 : inout std_logic;                                 -- P23 Z80 DATA BUS H4
        LD6                 : inout std_logic;                                 -- P21 Z80 DATA BUS J2
        LD7                 : inout std_logic;                                 -- P19 Z80 DATA BUS D1
        LA15                : inout std_logic;                                 -- P17 Z80 ADDR BUS A1
        LA14                : inout std_logic;                                 -- P15 Z80 ADDR BUS F1
        LA13                : inout std_logic;                                 -- P13 Z80 ADDR BUS C2
        LA12                : inout std_logic;                                 -- P9 Z80 ADDR BUS L3
        LA11                : inout std_logic;                                 -- P7 Z80 ADDR BUS G1
        LA10                : inout std_logic;                                 -- P5 Z80 ADDR BUS K4
        LA9                 : inout std_logic;                                 -- P3 Z80 ADDR BUS L1
        LA8                 : inout std_logic;                                 -- P1 Z80 ADDR BUS K2

        -- J11 CONNECTOR 12 PIN (PS/2 & Z80 Control)
        LKB_DATA            : inout std_logic;                                 -- P5 PS/2 Data Line H5
        LKB_CLOCK           : inout std_logic;                                 -- P7 PS/2 Clock Line H8
        LRESET_N            : in  std_logic;                                   -- P9 Global Reset G7 (Input from Z80 Logic/Button)
        LBUSACK_N           : in  std_logic;                                   -- P11 Z80 BUS ACK F5 (Input from Z80)

        LCLOCK              : out std_logic;                                   -- P6 Z80 Clock Pin J5 (Output to Z80)
        LINT_N              : out std_logic;                                   -- P8 Interrupt Request H7 (Output to Z80)
        LBUSREQ_N           : out std_logic;                                   -- P10 Bus Request G8 (Output to Z80)
        LWR_N               : out std_logic;                                 -- P12 Low-Voltage Write Strobe G5 (Output from MMU/FPGA) input for flashprog

        -- J12 CONNECTOR 12 PIN (Z80 Control Inputs & Audio)
        LWR_CPU_N           : in  std_logic;                                   -- P5 Z80 /WR_N signal from Z80 L5
        L_RD_N              : inout  std_logic;                                -- P7 Low-Voltage Read Strobe K11 (Input from Z80) 
        L_IORQ_N            : in  std_logic;                                   -- P9 Low-Voltage I/O Request E11 (Input from Z80)
        L_MREQ_N            : in  std_logic;                                   -- P11 Low-Voltage Memory Request A11 (Input from Z80)

        L_M1_N              : in std_logic;                                    -- P6 Z80 M1 K5 (Input from Z80)
        L_NMI_N             : inout std_logic;                                 -- P8 Z80 NMI InOut signal def IN L11
        SCL                 : inout std_logic;                                   -- P10 SCL E10
        SDA                 : inout std_logic;                                 -- P12 SDA A10

        --DUMMY use for spi on pico with the CTS_N
        spi_clk_pad  : inout std_logic;                                         -- H11 (btn_s1)
        spi_csn_pad  : inout std_logic;                                         -- H10 (btn_s2)
        
        -- J13 CONNECTOR 12 PIN (HDMI/DVI CONNECTIONS) Only the positive the negative are handled as PAIR
        D2N                 : out std_logic;                                   -- P5 TMDS Data Negative 2   C11
        D1N                 : out std_logic;                                   -- P7 TMDS Data Negative 1   B11
        D0N                 : out std_logic;                                   -- P9 TMDS Data Negative 0   D11
        CKN                 : out std_logic;                                   -- P11 TMDS Clock Negative   G11

        D2P                 : out std_logic;                                   -- P6 TMDS Data Positive 2   C10
        D1P                 : out std_logic;                                   -- P8 TMDS Data Positive 1   B10
        D0P                 : out std_logic;                                   -- P10 TMDS Data Positive 0  D10
        CKP                 : out std_logic                                    -- P12 TMDS Clock Positive   G10

    );
end Z80_FPGA_SYSTEM;

  


architecture structural of Z80_FPGA_SYSTEM is

 
 -- --- Internal Bus Vectors (For easy use within the FPGA logic) ---
    -- PHYS_ADDR_BUS_INT is the full 21-bit physical address for memory access (A0-A20)
    signal PHYS_ADDR_BUS_INT    : std_logic_vector(19 downto 0);
    signal OUT_ADDR             : std_logic_vector(19 downto 0);
    signal EA_INT               : std_logic_vector(19 downto 13); -- Extended Address A13-A19
    signal Z80_LA_BUS_INT       : std_logic_vector(15 downto 0);
    signal Z80_DATA_IN_INT      : std_logic_vector(7 downto 0);
    signal Z80_DATA_OUT_INT     : std_logic_vector(7 downto 0);
    signal nIORQ_r              : std_logic;
    signal nMREQ_r              : std_logic;
    signal nWR_CPU_r            : std_logic;
    signal nRD_CPU_r            : std_logic;
    signal nBusAck              : std_logic;
    signal OUT_ADDR_ENB         : std_logic;

    -- Derived Clock Signals
    signal CLK_Z80_INT          : std_logic := '0'; -- Z80 Operating Clock (Output from Clock Manager)
    signal CLK_PIXEL_INT        : std_logic := '0'; -- 40 Mhz Video Clock (Output from Clock Manager)
    signal CLK_SN76489_INT      : std_logic := '0'; -- 4MHz Audio Clock
    signal CLK_AY38912_INT      : std_logic := '0'; -- 2MHz Audio Clock
    signal CLK_TMDS_INT         : std_logic := '0'; -- 200MHz TMDS Clock
    signal clock_en_n           : std_logic := '0'; -- Main Clock disable when 0
    
    -- MMU Signals
    signal MMU_EA_INT           : std_logic_vector(20 downto 13); -- Extended Address A13-A20
    signal MMU_nCE0             : std_logic; -- 1MB SRAM CE (LRAMEN3_N)
    signal MMU_nCE1             : std_logic; -- 512KB Flash CE (LRAMEN2_N)
    signal MMU_nCE2             : std_logic; -- 64KB Video RAM CE (Internal only)
    signal MMU_WR               : std_logic; --WR signal with write protect
    signal sFPGA_BANK_WE        : STD_LOGIC := '0' ; --active high
    signal sFPGA_BANK_SEL       : STD_LOGIC_VECTOR(2 downto 0);
    signal sFPGA_BANK_PAGE      : STD_LOGIC_VECTOR(7 downto 0);
    
    -- MMU Control Signals generated by the Bus Arbiter
    signal nINTMMU              : std_logic := '1'; -- Port 0: Map Registers (Active Low)
    signal nINTMMU_ro           : std_logic := '1'; -- Port 1: Set RO (Active Low)
    signal nINTMMU_rw           : std_logic := '1'; -- Port 2: Set RW (Active Low)
    signal sBANK0_PAGE          : std_logic_vector(7 downto 0);
    signal sBANK1_PAGE          : std_logic_vector(7 downto 0);
    signal sBANK2_PAGE          : std_logic_vector(7 downto 0);
    signal sBANK3_PAGE          : std_logic_vector(7 downto 0);
    signal sBANK4_PAGE          : std_logic_vector(7 downto 0);
    signal sBANK5_PAGE          : std_logic_vector(7 downto 0);
    signal sBANK6_PAGE          : std_logic_vector(7 downto 0);
    signal sBANK7_PAGE          : std_logic_vector(7 downto 0);
    signal sMMURD               : std_logic := '1'; -- Port 0: Read banks (Active Low)  
    signal sMMUBank             : std_logic_vector(7 downto 0);
    signal sMMUBank_raw         : std_logic_vector(7 downto 0);
    signal s_SYS_BANK_WE        : STD_LOGIC := '0' ; --active high
    signal s_SYS_BANK_SEL       : STD_LOGIC_VECTOR(2 downto 0);
    signal s_SYS_BANK_PAGE      : STD_LOGIC_VECTOR(7 downto 0);
    signal s_mmu_banks          : t_mmu_banks;
    signal s_mmu_intf           : t_mmu_intf;

    
    -- General Control Signals
    signal nINT_REQ_PERIPH      : std_logic := '1'; -- Master Interrupt Request from all peripherals (Active Low)
    
    -- Video Ram Signals
    signal VRAM_DATA_TO_CPU     : std_logic_vector(7 downto 0); -- Data read from VRAM Port A
    signal VRAM_DATA_TO_VCTRL   : std_logic_vector(7 downto 0); -- Data read from VRAM Port B (Pixel data)
    signal CLK_PIXEL_SYS        : std_logic;      -- High-speed Video Clock
    signal VCTRL_ADDR_BUS       : std_logic_vector(15 downto 0); -- Address from the Video Controller

    -- Clock Manager Control Register
    signal Z80_CLK_SEL_REG      : std_logic_vector(7 downto 0) := (others => '0'); -- Default to 2MHz (selection '000')
    signal nCLK_SEL             : std_logic := '1'; -- Read/Write strobe for the clock selection register
    signal clk_reg_out          : std_logic_vector(7 downto 0) := (others => '0'); -- read the real mhz as number


    SIGNAL Z80_IO_ADDR          : STD_LOGIC_VECTOR(7 DOWNTO 0);
    signal sEnableDataOut       : std_logic :='1'; --Enables data output from the fpga to databus
    signal l_wait_n             : std_logic :='1'; --for wait states freezes cpu when 0
    signal freeze_req           : std_logic; --for freezeing the clock
    signal freeze_latch         : std_logic := '0';
    

    -- ***************************************************************
    -- ** SIGNALS FOR ASYNCHRONOUS RESET SYNCHRONIZATION **
    -- ***************************************************************
    signal reset_n_sync1    : std_logic := '0'; -- Stage 1 (Active Low)
    signal reset_n_sync2    : std_logic := '0'; -- Synchronized Reset (Active Low)
    signal reset_a_sync     : std_logic := '1';        -- Synchronized Reset (Active High) for DPVRAM
    signal nreset           : std_logic := '0'; -- Synchronized Reset (Active Low) copy of reset_n_sync2
    -- ***************************************************************

    -- Debounce tracking (Assuming a slow 100Hz to 1kHz sample clock, or a large counter)
    signal nmi_sync_reg : std_logic_vector(2 downto 0) := (others => '1');
    signal nmi_debounced : std_logic := '1';
    signal nmi_debounced_prev : std_logic := '1';
    -- Signal to safely read what the NMI line is doing
    signal nmi_input_clean : std_logic;
    -- Internal control signal. Set this to '1' when the FPGA needs to pull the NMI pin low.
    signal fpga_drive_nmi_low : std_logic := '0';
    -- Debounce timer counter (Adjust maximum value based on your master clock speed)
    -- To get ~10ms of filter time with a 50MHz clock, count to 500,000.
    signal debounce_counter : integer range 0 to 500000 := 0;
    -- The final usable, clean trigger signal
    signal nmi_triggered : std_logic := '0';
    --we are in flash ram mode when 0 currently triggered by NMI
    signal flash_prog : std_logic := '1';




    --BUS ARBITER 
    signal BADEV1           : std_logic;
    signal BADEV2           : std_logic;
    signal BA_WAIT_N        : std_logic;
    signal BA_BUSREQ_N      : std_logic;
    
    signal Z80_In_raw       : t_z80_to_sys_raw;
    signal master_in        : t_z80_to_system;
    signal master_out       : t_system_to_z80;
    signal sOTSigs_in       : t_ot_sigs_to_system;
    signal sOTSigs_out      : t_ot_sigs_from_system;

    signal sISDout      : std_logic;
    signal sDataout     : STD_LOGIC_VECTOR(7 DOWNTO 0);



    -- INTERNAL RAM SIGNALS
    signal VRAM_CE_CPU_N    : std_logic; 
    signal VRAM_CE_CPU      : std_logic; 
    signal VRAM_WR          : std_logic; 



    -- ***************************************************************
    -- Signals for the UART (16C550 compatible) component
    -- These bridge the Z80 bus logic to the actual UART core instance.
    -- ***************************************************************
    --signal s_z80_addr      : std_logic_vector(7 downto 0);
    signal s_z80_data_in   : std_logic_vector(7 downto 0);
    signal s_z80_data_out  : std_logic_vector(7 downto 0);
    signal s_z80_iorq_n    : std_logic;
    signal s_z80_rd_n      : std_logic;
    signal s_z80_wr_n      : std_logic;
    signal s_z80_int_n     : std_logic;
    signal UART_nCS        : std_logic;
    signal s_uart_data_out : std_logic_vector(7 downto 0);
    signal sCTS_N          : std_logic;
    signal sCTS_Int          : std_logic;
    signal s_TestSig       : std_logic;

  
    -- Signals for global bus arbitration (connect these to your physical pins)
    signal L_BUSRQ_N_S         : std_logic; -- Connect this to your physical /BUSRQ pin

    -- Signal declarations for PS/2 Keyboard
    signal PS2_DSn        : std_logic := '1';  --ps/2 keyboard port signal 
    signal sPS2_BTRDY     : std_logic ; --ps/2 keyboard has a byte active low
    signal sPS2_READ      : std_logic := '0'; --1 when signaling key was read so get another
    signal PS2_DATA_OUT   : std_logic_vector(7 downto 0);
    
    signal sKB_CLOCK      : std_logic := '1'; 
    signal sKB_DATA       : std_logic := '1'; 

    -- Signal declarations for I2C
    signal i2c_data_out : std_logic_vector(7 downto 0);
    signal sSCL       : std_logic;
    signal sSDA       : std_logic;
    signal I2C_CSn    : std_logic;
    signal o_rdata  : std_logic_vector(7 downto 0);
    signal o_int    : std_logic;

    signal i_tx_en  : std_logic := '0';
    signal i_waddr  : std_logic_vector(2 downto 0) := (others=>'0');
    signal i_wdata  : std_logic_vector(7 downto 0) := (others=>'0');

    signal i_rx_en  : std_logic := '1';
    signal i_raddr  : std_logic_vector(2 downto 0) := "100";
    signal wr_sync1, wr_sync2 : std_logic;
    signal rd_sync1, rd_sync2 : std_logic;



    -- signals fro video generation
    -- Internal Video Bus Signals
    signal video_timing     : video_bus_in;      
     -- The multiplexed bus sent to the HDMI controller
    signal selected_video   : video_bus_out;

    --SND76489 SIGNALS
    signal SN_DSn           : std_logic; --for SN76489
    -- Internal signals for the state machine FOR WAIT SIGNAL
    signal wait_counter : integer range 0 to 255 := 0;
    signal state        : std_logic := '0'; -- 0: IDLE, 1: WAITING
 
    --SYSTEMS Signals
        --Generic
    signal v80_bus_out      : video_bus_out;  --demo  -- Video Output from Video Systems
    signal bootld_out       : t_system_to_z80; --Bus Arbiter out signals
    signal sDMSigs_out      : t_ot_sigs_from_system;
        --BootL
    signal bootl_bus_out    : video_bus_out;  --Atlas video controller
    signal bootl_out        : t_system_to_z80;
    signal VBL_ADDR_BUS     : std_logic_vector(15 downto 0); -- Address from the Video Controller
        --Atlas
    signal atlas_bus_out    : video_bus_out;  --Atlas video controller
    signal atlas_out        : t_system_to_z80;
    signal VAT_ADDR_BUS     : std_logic_vector(15 downto 0); -- Address from the Video Controller
        --Newbrain
    signal nb_bus_out       : video_bus_out;  --Newbrain video controller
    signal nb_regs          : t_video_regs;   --Newbrain video registers 
    signal nb_out           : t_system_to_z80;
    signal VNB_ADDR_BUS     : std_logic_vector(15 downto 0); -- Address from the Video Controller
    signal NB_ORIG          : std_logic := '0';
    signal NB_CPM           : std_logic := '0';
    signal NB_EXP           : std_logic := '0';
        --Spectrum
    signal zx_bus_out       : video_bus_out;  --ZX Spectrum video controller
    signal zx_regs          : t_video_regs;   --Newbrain video registers 
    signal zx_out           : t_system_to_z80;
    signal VZX_ADDR_BUS     : std_logic_vector(15 downto 0); -- Address from the Video Controller
    signal szxSigs_out      : t_ot_sigs_from_system;
    signal sIS_SPECTRUM     :std_logic:='0';
    signal sSPEC_icept_actv :std_logic:='0';
--    signal sSPEC_BANK_PAGE  : std_logic_vector(7 downto 0) := (others => '0');    
--    signal sSPEC_BANK_SEL   : std_logic_vector(2 downto 0) := (others => '0'); --bank selection 0-7
--    signal sSPEC_BANK_WE    : std_logic;
 
        --Amstrad
    signal am_bus_out       : video_bus_out;  --Amstrad video controller
    signal am_regs          : t_video_regs;   --Newbrain video registers 
    signal am_out           : t_system_to_z80;
    signal VAM_ADDR_BUS     : std_logic_vector(15 downto 0) := (others => '0'); -- Address from the Video Controller
    signal sAMSigs_out      : t_ot_sigs_from_system;
    signal sCPC_BANK_PAGE   : std_logic_vector(7 downto 0) := (others => '0');    
    signal sCPC_BANK_SEL    : std_logic_vector(2 downto 0) := (others => '0'); --bank selection 0-7
    signal sCPC_BANK_WE     : std_logic;



        --NMI tools
    signal sTools_Act       : std_logic := '0'; -- active high
    signal sKEYCONS         : std_logic := '0'; -- active high
    signal sNMI_KEY         : std_logic := '0'; -- active high
    signal sNMI_PS2_Read    : std_logic := '0'; -- active high
    signal sNMI_NMI_n       : std_logic := '1'; -- active low
    signal sNMI_BANK_PAGE   : std_logic_vector(7 downto 0); -- page to put in bank
    signal sNMI_BANK_SEL    : std_logic_vector(2 downto 0); --bank select 0-7
    signal sNMI_BANK_WE     : std_logic := '0'; -- active high
    signal sNMI_HOLD_N      : std_logic := '1'; -- active low: freeze Z80 clock for NMI MMU handoff
    signal sNMI_DEFER       : std_logic := '0'; -- high: delay pending tool-key NMI requests
    signal sNewByteForNMI   : std_logic := '0'; -- active high
    signal sNMIClear        : std_logic := '1'; -- active low
    signal sZ80_SP          : std_logic_vector(15 downto 0); -- Z80 Stack Pointer
    -- sram clear

    signal CLEAR_ACTIVE : std_logic;

    signal CLEAR_START  : std_logic;
    signal CLEAR_BUSY    : std_logic := '0';
    signal CLEAR_DONE    : std_logic := '0';

    signal CLEAR_PAGE   : std_logic_vector(7 downto 0);

    signal CLEAR_ADDR   : std_logic_vector(19 downto 0);
    signal CLEAR_DATA   : std_logic_vector(7 downto 0);

    signal CLEAR_CE_N   : std_logic;
    signal CLEAR_WE_N   : std_logic;
    signal SRAM_WR_N_INT : std_logic;
    signal CLEAR_BUSREQ_N : std_logic :='1'; --0 to ask for busreq 

    --signal to issue the start safely only once
    signal first_out_seen : std_logic := '0';

    --CDT tape
    signal sTapeLoaded  : std_logic := '0';
    signal sCDT_Reg     : std_logic_vector(7 downto 0):=x"00";
    signal sTapeBitout  : std_logic := '0';

    --==========ARM CPU Interface====================
    -- UART & I2C Interfaces

    -- Z80 side register-interface strobes
    signal z80_tx_en : std_logic := '0';
    signal z80_rx_en : std_logic := '0';

    -- ARM side register interface (from cpu_top_level)
    signal arm_tx_en : std_logic;
    signal arm_rx_en : std_logic;
    signal arm_addr  : std_logic_vector(2 downto 0);
    signal arm_wdata : std_logic_vector(7 downto 0);

    -- I2C interrupt gated to the ARM
    signal o_int_arm : std_logic;

    -- Output register from the ARM (used by sCDT_Regout)
    signal sCDT_Regout_arm : std_logic_vector(7 downto 0);


    signal z80_uart_idle : std_logic := '0';

    

    -- I2C monitor
    constant I2C_IDLE_WAIT_CLKS : natural := 32;

    signal scl_q, sda_q    : std_logic_vector(1 downto 0) := "11";
    signal i2c_idle_cnt    : natural range 0 to I2C_IDLE_WAIT_CLKS := 0;
    signal z80_i2c_idle : std_logic := '0';

    -- Signal for CPU Master Control
    signal arm_master          : std_logic := '0';
    signal arm_grant           : std_logic := '0';
    signal arm_IsInControl     : std_logic := '0';
    
    signal arm_dbg_cmd        : std_logic_vector(7 downto 0);

    -- External SRAM / Flash Interface
    signal ext_sram_addr : std_logic_vector(19 downto 0);
    signal ext_sram_dq   : std_logic_vector(7 downto 0);
    signal ext_sram_ce_n : std_logic;
    signal ext_sram_oe_n : std_logic;
    signal ext_sram_we_n : std_logic;

    -- Boot / Control Signals
    signal boot_start    : std_logic := '0';
    signal boot_done     : std_logic := '0';
    signal copy_flash_done : std_logic := '0'; --goes to 1 when the copy started
    signal Arm_Disable   :std_logic := '0';

    signal ARM_busreq_n  : std_logic := '1';

    ----------------------------------------------------
    -- Internal UART Signals
    ----------------------------------------------------
    signal hw_tx,   pico_tx   : std_logic;
    signal hw_rx,   pico_rx   : std_logic;

    ----------------------------------------------------
    -- Internal I2C Signals
    ----------------------------------------------------
    -- Signals for HW IP (F_I2C_MASTER_Top)
    signal hw_scl_oe          : std_logic;
    signal hw_sda_oe          : std_logic;

    -- end arm interface

    signal system_selection : unsigned(3 downto 0) := (others => '0');
    signal system_subtype   : unsigned(3 downto 0) := (others => '0');
    signal system_full      : std_logic_vector(7 downto 0) := (others => '0');    


    constant CLK_FREQ : integer := 1*50000000;
    signal counter : integer range 0 to CLK_FREQ-1 := 0;
    signal one_sec : std_logic := '0';

--debug signals
    signal capturedata : std_logic := '0';
    signal write_event : std_logic := '0';
    signal write_count : integer range 0 to 15 := 0;
    signal wr_strobe_d1, wr_strobe_d2 : std_logic := '1';
    signal z80_strobe_raw : std_logic;
    signal sync_reg1, sync_reg2, sync_reg3 : std_logic := '1';
    signal pulse_timer : integer range 0 to 7 := 0;
    signal event_processed : std_logic := '0';


    signal AM_CAPTURE     :std_logic :='0';
    signal amcap          : integer range 0 to 700 := 0;
    signal L_MREQ_N_pre   :std_logic :='1';
    signal RDING          :std_logic :='0';





  


begin

    -- ***************************************************************
    -- ** ROBUST RESET SYNCHRONIZATION PROCESS                      **
    -- ***************************************************************
    PROCESS (CLK_Z80_INT, LRESET_N)
    BEGIN
        IF LRESET_N = '0' then
            -- Asynchronously force everything to reset state immediately
            reset_n_sync1 <= '0';
            reset_n_sync2 <= '0';
        ELSIF rising_edge(CLK_Z80_INT) THEN
            -- Synchronous release path
            reset_n_sync1 <= '1';
            reset_n_sync2 <= reset_n_sync1;
        END IF;
    END PROCESS;

    -- Invert the final synchronized active-low signal to get active-high reset for DPVRAM
    reset_a_sync <= NOT reset_n_sync2;
    nreset <= reset_n_sync2;


    -- ***************************************************************
    -- ** NMI BUTTON DEBOUNCER AND EDGE-TRIGGER DETECTOR **
    -- ***************************************************************
    process(CLK_IN,reset_n_sync2)
    begin
        if reset_n_sync2 = '0' then
            nmi_sync_reg        <= (others => '1');
            nmi_debounced       <= '1';
            nmi_debounced_prev  <= '1';
            debounce_counter    <= 0;
            nmi_triggered       <= '0';
        elsif rising_edge(CLK_IN) then
            -- 1. Pass through a shift register to eliminate metastability 
            nmi_sync_reg <= nmi_sync_reg(1 downto 0) & nmi_input_clean;        

            -- Default state: strobe is low unless an edge is explicitly detected
            nmi_triggered <= '0';

            -- 2. Debouncer Filter
            -- Wait for the input to remain absolutely stable for our timer duration
            if nmi_sync_reg(2) /= nmi_debounced then
                if debounce_counter = 500000 then -- (~10ms filter window at 50MHz)
                    nmi_debounced <= nmi_sync_reg(2);
                    debounce_counter <= 0;
                else
                    debounce_counter <= debounce_counter + 1;
                end if;
            else
                debounce_counter <= 0; -- Reset counter if signal glitches back
            end if;

            -- 3. Edge Detection
            -- Track the history of the cleaned signal
            nmi_debounced_prev <= nmi_debounced;

            -- If it was high on the last clock cycle, but is low right now: Trigger!
            if (nmi_debounced_prev = '1' and nmi_debounced = '0') then
                nmi_triggered <= '1'; -- Fires high for exactly one clock cycle          
            end if;

        end if;
    end process;

    process(CLK_IN,nreset)
    begin
       if nreset = '0' then
            counter <= 0;
            one_sec <= '0';

        elsif rising_edge(CLK_IN) then
           -- one_sec <= '0';

            if counter = CLK_FREQ-1 then
                counter <= 0;
                one_sec <= '1';
            else
                counter <= counter + 1;
            end if;
        end if;
    end process;


    -- clear sram after reset on 1st out and only once
    process(CLK_IN, nreset)
    begin
        if nreset = '0' then
            first_out_seen <= '0';
            clear_start    <= '0';
            copy_flash_done <= '0';
            boot_start     <= '0';
        elsif rising_edge(CLK_IN) then
            -- Default: one-clock pulse
            clear_start <= '0';
            boot_start <= '0';
            if first_out_seen = '0' then
                if (nIORQ_r = '0') and                          --out 00,xx
                   (nWR_CPU_r   = '0') and
                   (Z80_LA_BUS_INT(7 downto 0) = x"00") then

                    clear_start    <= '1';          --clear page start
                    first_out_seen <= '1';
                end if;
            elsif CLEAR_DONE='1' and copy_flash_done='0'  then
                boot_start <= '1';                  --copy flash page to rv32 ram
                copy_flash_done <= '1';              
            end if;
        end if;
    end process;

    -- ***************************************************************
    -- ** PIN TO INTERNAL VECTOR MAPPING (CONVENIENCE) **
    -- ***************************************************************

    PROCESS(CLK_Z80_INT, LRESET_N)
    BEGIN
        IF LRESET_N = '0' THEN
            Z80_LA_BUS_INT   <= (others => '0');
            Z80_DATA_IN_INT  <= (others => '0');
            nIORQ_r          <= '1';
            nMREQ_r          <= '1';
            nWR_CPU_r        <= '1';
            nRD_CPU_r        <= '1';
            nBusAck          <= '1';
        ELSIF rising_edge(CLK_Z80_INT) THEN
            -- Capture the buses synchronously
            Z80_LA_BUS_INT <= LA15 & LA14 & LA13 & LA12 & LA11 & LA10 & LA9 & LA8 &
                            LA7 & LA6 & LA5 & LA4 & LA3 & LA2 & LA1 & LA0;
        
            Z80_DATA_IN_INT <= LD7 & LD6 & LD5 & LD4 & LD3 & LD2 & LD1 & LD0;           

            nIORQ_r <= L_IORQ_N; 
            nMREQ_r <= L_MREQ_N;
            nWR_CPU_r <= LWR_CPU_N;
            nRD_CPU_r <= L_RD_N;
            nBusAck <= LBUSACK_N;
        END IF;
     
    END PROCESS;
    
    EA_INT <= EA19 & EA18 & EA17 & EA16 & EA15 & EA14 & EA13; 

    -- C. Full Physical Address (A0-A19) construction
    -- A0-A12 from Z80; A13-A19 from MMU OR OTHER DEVICE
    PHYS_ADDR_BUS_INT <= EA_INT & Z80_LA_BUS_INT(12 downto 0);

  -- ***************************************************************
    -- ** CLOCK MANAGER INSTANTIATION **
    -- ***************************************************************
    
    clock_inst: entity work.Clock_Manager
        port map (
            CLK_IN              => CLK_IN,
            RST_N               => clock_en_n,
            Z80_CLK_SEL         => Z80_CLK_SEL_REG,         -- Input from Z80 control register
            CLK_Z80             => CLK_Z80_INT,             -- Output to Z80 (LCLOCK pin)
            CLK_PIXEL           => CLK_PIXEL_INT,            -- Output for DVI/HDMI serializer
            CLK_SN76489         => CLK_SN76489_INT,         -- Output for SN76489 (LAUD_CLK pin)
            CLK_AY38912         => CLK_AY38912_INT          -- Output for AY38912 (Internal signal)
        );
      clock_en_n <= '1'; --TEMP??
  
    -- Connect Clock Manager outputs to physical pins
--    LCLOCK   <= CLK_Z80_INT;
  --  LAUD_CLK <= CLK_SN76489_INT; --not used
    -- CLK_TMDS_INT and CLK_AY38912_INT are used internally

    TMDS_PLL_Core : entity work.Clock_TMDS
        port map (
            clkin           => CLK_IN,          -- Connects 50MHz external clock
            clkout0         => CLK_TMDS_INT,    -- Internal 200 MHz signal
            mdclk           => CLK_IN           -- Tie unused DRP clock to main clock for stability
        );


    -- ***************************************************************
    -- ** Z80 CLOCK SELECTION REGISTER (Port 04H) **
    -- ***************************************************************
    
 -- The Z80 clock selection register write strobe is *dedicately* decoded here.
    -- nCLK_SEL is active low ('0') only when:
    -- 1. IORQ is active low (L_IORQ_N = '0')
    -- 2. WR is active low (LWR_CPU_N = '0')
    -- 3. Address lines A0-A7 match CLK_SEL_PORT_ADDR (x"04")
     
    -- Clock Select Register Latch
    -- Latching data synchronously with the main system clock (50MHz)
    process (CLK_IN, LRESET_N, Z80_CLK_SEL_REG)
    begin
        if LRESET_N = '0' then
            -- Reset to default speed (2MHz, selection "000")
            --Z80_CLK_SEL_REG <= (others => '0'); 
            Z80_CLK_SEL_REG <= "00000001"; --4 mhz            
        elsif rising_edge(CLK_IN) then
            -- Latch the data if it is an I/O Write cycle to port 04H
            if nCLK_SEL = '0' and nWR_CPU_r='0' then
                 Z80_CLK_SEL_REG <= Z80_DATA_IN_INT;                 
            end if;
        end if;

       WITH (std_logic_vector'("001") WHEN LRESET_N = '0' ELSE Z80_CLK_SEL_REG(2 DOWNTO 0)) SELECT
         clk_reg_out <= 
            x"02" WHEN SEL_2MHZ_C,   -- 2 MHz
            x"04" WHEN SEL_4MHZ_C,   -- 4 MHz
            x"08" WHEN SEL_8MHZ_C,   -- 8 MHz
            x"0C" WHEN SEL_12MHZ_C,  -- 12 MHz
            x"10" WHEN SEL_16MHZ_C,  -- 16 MHz
            x"14" WHEN SEL_20MHZ_C,  -- 20 MHz
            x"0A" WHEN SEL_10MHZ_C,  -- 10 MHz
            x"02" WHEN OTHERS;       -- Default

    end process;

  
    process (CLK_IN, LRESET_N)
    begin
        if LRESET_N = '0' then
            Arm_Disable <=  '0';
        elsif rising_edge(CLK_IN) then
             Arm_Disable <= '1' when one_sec='0' and sPS2_BTRDY='1' and PS2_DATA_OUT=x"76"; --ESC PS/2 Code
        end if;
    end process;

    ------------------------------------------------------------------
    -- Master Unified System Container Instantiation
    ------------------------------------------------------------------
    u_System_TOP : entity work.System_TOP
        port map (
            CLK_FPGA     => CLK_IN,         -- Primary FPGA System Clock
            CLK_Z80      => CLK_Z80_INT,    -- Operating Z80 Clock
            nRESET       => nReset,           -- Global Active-Low Reset

            Z80_In_raw   => Z80_In_raw,
            -- Control & Bus Records
            Z80_In       => master_in,          -- Input record from Z80 bus
            Z80_Out      => master_out,         -- Output record to Z80 / multiplexers
            OTSigs_in    => sotsigs_in,         -- Inputs from MMU, SPI, System Select
            OTSigs_out   => sotsigs_out,        -- Outputs to peripherals & system status

            -- Master HDMI / Video Generator Timing
            V_IN         => video_timing,    -- Pixel timing reference input
            V_OUT        => selected_video,   -- Active system pixel output stream

            -- Framebuffer / Shared VRAM Connections
            VRAM_DATA    => VRAM_DATA_TO_VCTRL,   -- VRAM Data Read Bus
            VRAM_ADDR    => VCTRL_ADDR_BUS,       -- VRAM Address Bus

            -- MMU interface to set pages in banks
            MMU_INTF     => s_mmu_intf,

            -- MMU Banks info
            MMU_Banks    => s_mmu_banks
        );

        s_SYS_BANK_WE   <= s_mmu_intf.FPGA_MMU_WE;
        s_SYS_BANK_SEL  <= s_mmu_intf.FPGA_MMU_BANK;
        s_SYS_BANK_PAGE <= s_mmu_intf.FPGA_MMU_PAGE;

        s_mmu_banks.Bank0 <= sBANK0_PAGE;
        s_mmu_banks.Bank1 <= sBANK1_PAGE;
        s_mmu_banks.Bank2 <= sBANK2_PAGE;
        s_mmu_banks.Bank3 <= sBANK3_PAGE;
        s_mmu_banks.Bank4 <= sBANK4_PAGE;
        s_mmu_banks.Bank5 <= sBANK5_PAGE;
        s_mmu_banks.Bank6 <= sBANK6_PAGE;
        s_mmu_banks.Bank7 <= sBANK7_PAGE;


        --Z80 In signals
        Z80_In_raw.Z80_DATA_raw    <= LD7 & LD6 & LD5 & LD4 & LD3 & LD2 & LD1 & LD0;
        Z80_In_raw.Z80_ADDR_raw    <= LA15 & LA14 & LA13 & LA12 & LA11 & LA10 & LA9 & LA8 &
                            LA7 & LA6 & LA5 & LA4 & LA3 & LA2 & LA1 & LA0;
        Z80_In_raw.Z80_MREQ_N_raw  <= L_MREQ_N;
        Z80_In_raw.Z80_IORQ_N_raw  <= L_IORQ_N;
        Z80_In_raw.Z80_M1_N_raw    <= L_M1_N;
        Z80_In_raw.Z80_WR_N_raw    <= LWR_CPU_N;
        Z80_In_raw.Z80_RD_N_raw    <= L_RD_N;        
        Z80_In_raw.BUS_ACK_N_raw   <= LBUSACK_N;
        Z80_In_raw.INT_REQ_N_raw   <= LINT_N;

        --Z80 In signals synced with the z80 clock
        master_in.Z80_DATA    <= Z80_DATA_IN_INT;
        master_in.Z80_ADDR    <= Z80_LA_BUS_INT;
        master_in.Z80_MREQ_N  <= nMREQ_r;
        master_in.Z80_IORQ_N  <= nIORQ_r;
        master_in.Z80_M1_N    <= L_M1_N;
        master_in.Z80_WR_N    <= nWR_CPU_r;
        master_in.Z80_RD_N    <= nRD_CPU_r;        
        master_in.BUS_ACK_N   <= LBUSACK_N;
        master_in.INT_REQ_N   <= nINT_REQ_PERIPH;

        --Other system In signals
        sotsigs_in.PS2_BT_Avail <= sPS2_BTRDY when sNewByteForNMI='0' else '0'; --active high only activate if nmi does not want it
        sotsigs_in.PS2_DATA     <= PS2_DATA_OUT;
        sotsigs_in.CPU_SPEED    <= clk_reg_out;
        sotsigs_in.ToolActive   <= sTools_Act;  
        sotsigs_in.Z80_SP       <= sZ80_SP;  
        sotsigs_in.LDIntceptAct <= sotsigs_out.LDIntceptAct; --just pass through set on loaders
        sotsigs_in.SYS_SEL      <= std_logic_vector(system_selection); -- set on system top
        sotsigs_in.SYS_SUBTYPE  <= sotsigs_out.SYS_SUBTYPE; --set on system top
        sotsigs_in.FrameStart   <= '1' when video_timing.h_cnt=0 and video_timing.v_cnt=1 else '0';
        sotsigs_in.TapeReg      <= sCDT_Reg;
        sotsigs_in.TapeBit      <= sTapeBitOut;
    -- General NMI-defer source. System_TOP selects the active system's
    -- OTSigs_out.NMI_DEFER; future global blockers can be ORed here.
    sNMI_DEFER              <= sotsigs_out.NMI_DEFER;
       
        --Z80 OUT signals
--        WITH system_selection SELECT
--        master_out <= bootld_out WHEN "0000",
--                      atlas_out WHEN "0001",
--                      nb_out    WHEN "0010",
--                      zx_out    WHEN "0011",
--                      am_out    WHEN "0100",
--                      bootld_out WHEN OTHERS;

        nINTMMU         <= master_out.MMU_nMAP_REG_N;
        nINTMMU_ro      <= master_out.MMU_nSET_RO_N;
        nINTMMU_rw      <= master_out.MMU_nSET_RW_N;
        BADEV1          <= master_out.DEV1;
        BADEV2          <= master_out.DEV2;
        nCLK_SEL        <= master_out.CLK_SEL_RG_N;
        UART_nCS        <= master_out.UART_CS_N;
        PS2_DSn         <= master_out.PS2_DS_N when sNMI_Key='0' else '1'; -- disable keyboard for z80 when handling a Fx key;
       -- VD_DSn          <= master_out.VD_DS_N ;
        I2C_CSn         <= master_out.I2C_CS_N;
       -- SYS_CSn         <= master_out.SYS_CS_N;
        BA_BUSREQ_N     <= master_out.Z80_BUSREQ_N;
        BA_WAIT_N       <= master_out.Z80_WAIT_N;
        LINT_N          <= master_out.Z80_INT_N; 
        sISDout         <= master_out.isDOut;
        sDataout        <= master_out.DataOut;

        process(CLK_IN, nReset)
        begin
            if nReset = '0' then
             sCDT_Reg<= x"00";
             sTapeLoaded <= '0';
            elsif rising_edge(CLK_IN) then
                -- Only bits 0, 3 and 4 are used by the tape interface.
                sCDT_Reg(7 downto 5) <= (others => '0');
                sCDT_Reg(2 downto 1) <= (others => '0');
                if system_selection = sys_BOOTLOADER then
                    sCDT_Reg(0) <= sotsigs_out.TapeReg(0); --bit 0 is tape loaded set from f4 and bootloader selected
                    sTapeLoaded <= sCDT_Reg(0);
                elsif system_selection = sys_NEWBRAIN then
                    sCDT_Reg(0) <= sTapeLoaded;         
                elsif system_selection = sys_AMSTRAD then
                   sCDT_Reg(4) <= sotsigs_out.TapeReg(4); --tape on /off 
                   sCDT_Reg(3) <= sTapeBitOut;
                   sCDT_Reg(0) <= sTapeLoaded;         
                end if; 
            end if;
        end process;
        sTapeBitOut <= sCDT_Regout_arm(0);--bit 0 is tape out

        system_selection <=  unsigned(sotsigs_out.SYS_SEL);
        system_subtype   <= sotsigs_out.SYS_SUBTYPE;
        system_full <= std_logic_vector(system_subtype) & std_logic_vector(system_selection); 

     NB_ORIG<='1' when system_selection=2 and (sotsigs_out.SYS_SUBTYPE/="0000" and sotsigs_out.SYS_SUBTYPE/="0100") else '0';
     NB_CPM <='1' when system_selection=2 and sotsigs_out.SYS_SUBTYPE(1)='1'  else '0'; --cpm or eim "0010" or "0011"
     NB_EXP <='1' when system_selection=2 and sotsigs_out.SYS_SUBTYPE="0011"  else '0';

    --active high signal to get another key from ps/2 FROM FPGA
     sPS2_READ <=    sNMI_PS2_Read when sNMI_KEY='1'
                else sotsigs_out.PS2_KEYB_READ  when system_selection=3 or system_selection=4 or NB_orig='1' --for zx spec or cpc 464
                else '0';


     -- ***************************************************************
    -- **  NMI MODULE INSTANTIATION **
    -- ***************************************************************


    U_Z80_NMI_HANDLER : entity work.Z80_NMI_Handler
        generic map (
            NMI_PULSE_CYCLES => 4
        )
        port map (
            CLK_IN        => CLK_IN,
            reset_n       => nReset,
     
            sPS2_BTRDY    => sPS2_BTRDY,
            sPS2_DATA     => PS2_DATA_OUT,
            sPS2_READ     => sNMI_PS2_Read,
            sNMIClear     => sNMIClear,         -- ack pulse, 1 cycle active low
            sNewByteForNMI=> sNewByteForNMI,    -- active high

     
            oKey_Consumed => sKEYCONS, --SIGNALS THAT NMI TOOK THE KEY
            NMI_Key       => sNMI_KEY, --signals that we are handling a NMI key (Fx)
     
            CPU_A         => Z80_LA_BUS_INT,
            CPU_D         => Z80_DATA_IN_INT,
            CPU_M1_n      => L_M1_N,
            CPU_MREQ_n    => nMREQ_r,
            CPU_RD_n      => nRD_CPU_r,
            CPU_WR_n      => nWR_CPU_r,
     
            NMI_n         => sNMI_NMI_n,
            NMI_DEFER     => sNMI_DEFER,
            Z80_SP        => sZ80_SP,
            TOOLS_ACTIVE  => sTools_Act, --active high
            Z80_HOLD_N    => sNMI_HOLD_N,
     
            MMU_ADDR      => sNMI_BANK_SEL,
            MMU_DATA      => sNMI_BANK_PAGE,
            MMU_WE        => sNMI_BANK_WE,
     
            MMU_BANK0_IN  => sBANK0_PAGE,
            MMU_BANK1_IN  => sBANK1_PAGE,
            MMU_BANK2_IN  => sBANK2_PAGE,
            MMU_BANK3_IN  => sBANK3_PAGE,
            MMU_BANK4_IN  => sBANK4_PAGE,
            MMU_BANK5_IN  => sBANK5_PAGE,
            MMU_BANK6_IN  => sBANK6_PAGE,
            MMU_BANK7_IN  => sBANK7_PAGE
        );

    -- ***************************************************************
    -- **  MMU INSTANTIATION **
    -- ***************************************************************

    mmu_inst: entity work.MMU
        port map (
            CLK     => CLK_IN,
            A13     => Z80_LA_BUS_INT(13),             -- LA13 from Z80 bus
            A14     => Z80_LA_BUS_INT(14),             -- LA14 from Z80 bus
            A15     => Z80_LA_BUS_INT(15),             -- LA15 from Z80 bus
            nMREQ   => nMREQ_r,                       -- Z80 Memory Request (Input)
            nINTMMU => nINTMMU,                        -- MMU Mapping Port (from Arbiter)
            nSET_RO => nINTMMU_ro,                     -- Set RO Port (from Arbiter)
            nSET_RW => nINTMMU_rw,                     -- Set RW Port (from Arbiter)
            nWR_CPU => nWR_CPU_r,                      -- Z80 Write Strobe (RAW Input)
            nRESET  => reset_n_sync2,                       -- Global System Reset
            DATA    => Z80_DATA_IN_INT,                -- Data to write to MMU registers (Page Number)
            FPGA_BANK_WE    => sFPGA_BANK_WE,          -- active high
            FPGA_BANK_SEL   => sFPGA_BANK_SEL,
            FPGA_BANK_PAGE  => sFPGA_BANK_PAGE,
            
            -- Outputs
            EA      => MMU_EA_INT,                     -- Extended Address A13-A20
            nWR_OUT => MMU_WR,                          -- Protected Write Strobe to memory chips (Output pin LWR_N) else NWR_CPU
            nCE0    => MMU_nCE0,                       -- CE for 1MB SRAM
            nCE1    => MMU_nCE1,                       -- CE for 512KB Flash
            nCE2    => MMU_nCE2,                       -- CE for 64KB Video RAM (used internally)
            nCE3    => open,                           -- Unconnected
            nCE4    => open,                           -- Unconnected
            MMU_BANK0_PAGE => sBANK0_PAGE,
            MMU_BANK1_PAGE => sBANK1_PAGE,
            MMU_BANK2_PAGE => sBANK2_PAGE,
            MMU_BANK3_PAGE => sBANK3_PAGE,
            MMU_BANK4_PAGE => sBANK4_PAGE,
            MMU_BANK5_PAGE => sBANK5_PAGE,
            MMU_BANK6_PAGE => sBANK6_PAGE,
            MMU_BANK7_PAGE => sBANK7_PAGE
        );


    sFPGA_BANK_WE   <=  sNMI_BANK_WE   when sTools_Act='1'  
                   else s_SYS_BANK_WE  when system_selection=2
                   else s_SYS_BANK_WE  when system_selection=3
                   else s_SYS_BANK_WE  when system_selection=4                    
                   else '0'; 
    sFPGA_BANK_SEL  <=  sNMI_BANK_SEL   when sTools_Act='1'
                   else s_SYS_BANK_SEL  when system_selection=2
                   else s_SYS_BANK_SEL  when system_selection=3
                   else s_SYS_BANK_SEL  when system_selection=4 
                   else (Others=>'0'); 
    sFPGA_BANK_PAGE <=  sNMI_BANK_PAGE  when sTools_Act='1'
                   else s_SYS_BANK_PAGE when system_selection=2
                   else s_SYS_BANK_PAGE when system_selection=3
                   else s_SYS_BANK_PAGE when system_selection=4 
                   else (Others=>'0');  


    -- Calculate VRAM Chip Enable (cea) based on MMU output (Active High required by Port A)
    VRAM_CE_CPU_N <= MMU_nCE2;
    VRAM_CE_CPU <= NOT VRAM_CE_CPU_N;
    VRAM_WR     <=  not MMU_WR;      --MMU_WR signal Wr signal with write protection


--========== debugging
    --AM_CAPTURE <= '1' WHEN system_selection=2 AND L_MREQ_N='0' and L_RD_N='0' AND Z80_LA_BUS_INT=x"8150"  ELSE '0';

    process(CLK_IN,nreset)
    begin
        if nReset='0' then
            amcap<=0;
            am_Capture <='0';
            L_MREQ_N_pre <='1';
            RDING <='0';
        elsif rising_edge(CLK_IN) then
          L_MREQ_N_pre <= nMREQ_r;  
          IF   L_MREQ_N_pre='1' and nMREQ_r='0' THEN
            RDING <='1';
          ELSIF L_MREQ_N_pre='1' and nMREQ_r='1' THEN
            RDING <='0';
          END IF;
--Z80_LA_BUS_INT=x"C0BB" OR
          if system_selection=2 AND RDING='1'  and nRD_CPU_r='0' and l_m1_n='0' AND ( Z80_LA_BUS_INT=x"9A17") then
            amcap <= amcap + 1;
            RDING <='0'; --ONLY ONE
          end if;
          if amcap=1 then
            am_Capture <='1';
          end if;  
        end if;
    end process;

--========== debugging  end


--========== SRAM CLEAR PAGE

    CLEAR_PAGE <= x"7f";

    u_sram_clear : entity work.SRAM_PAGE_CLEAR
    generic map (
        ADDR_WIDTH   => 20,
        PAGE_WIDTH   => 7,
        OFFSET_WIDTH => 13,
        WRITE_CYCLES => 3
    )
    port map (
        CLK         => CLK_IN,
        RESET_N     => nRESET,

        START       => CLEAR_START,
        PAGE_NUMBER => CLEAR_PAGE(6 downto 0),

        BUSACK_N    => LBUSACK_N,
        BUSREQ_N    => CLEAR_BUSREQ_N,

        SRAM_ADDR   => CLEAR_ADDR,
        SRAM_DATA   => CLEAR_DATA,
        SRAM_CE_N   => CLEAR_CE_N,
        SRAM_WE_N   => CLEAR_WE_N,

        BUSY        => CLEAR_BUSY,
        DONE        => CLEAR_DONE
    );


    DPVRAM_Inst : entity work.DPVRAM
    port map (
        -- === Port A: CPU Interface (R/W) === 
        clka        => NOT CLK_Z80_INT,
        reseta      => reset_a_sync,     -- Inverted Active Low Reset
        cea         => '1',              -- Inverted Active Low Chip Enable '1' IS ALWAYS ENABLE TO UPDATE ADDRESSES
        wrea        => VRAM_WR and VRAM_CE_CPU,          -- Inverted Active Low Write Enable
        ada         => MMU_EA_INT(15 downto 13) & Z80_LA_BUS_INT(12 downto 0), --was 15 downto 13) for 64kb
        dina        => Z80_DATA_IN_INT,      -- Z80 Data to VRAM
        douta       => VRAM_DATA_TO_CPU,      -- VRAM Data to Z80 MUX
        
        -- DPVRAM IP Core specific signals for Port A
        ocea        => '1',                   -- Output Clock Enable (Always enabled for bus interface)

        -- === Port B: Video Controller Interface (Read-Only) ===
        clkb        => CLK_PIXEL_INT,
        resetb      => reset_a_sync,     -- Invert Active Low Reset
        ceb         => '1',                   -- Always enabled for continuous video read
        wreb        => '0',                   -- Video Port is Read-Only (Always Disabled)
        adb         => VCTRL_ADDR_BUS(15 downto 0),        -- Address from Video Controller -- was VCTRL_ADDR_BUS
        dinb        => (others => '0'),       -- Not used (Read-Only port)
        doutb       => VRAM_DATA_TO_VCTRL,    -- VRAM Data to Video Output Logic

        -- DPVRAM IP Core specific signals for Port B
        oceb        => '1'                    -- Output Clock Enable (Always enabled for video)
    );


    -- PS2 controller
    PS2KeybCtrl : entity work.Z80_PS2_Bridge
    port map (
        CLK          => CLK_in,
        nRESET       => nRESET,
        PS2_DS_N     => PS2_DSn,       -- Your decoded signal from top-level
        PS2_BT_RDY   => sPS2_BTRDY,  -- Active high 
        FPGA_READ    => sPS2_READ, -- Active high
        NMIClear     => sNMIClear, --active low
        NewByteForNMI =>  sNewByteForNMI, --active high
        Z80_IO_ADDR  => Z80_LA_BUS_INT(7 downto 0),   -- Connect to Z80 address bus
        Z80_RD_N     => nRD_CPU_r,       -- Connect to Z80 RD signal
        Z80_WR_N     => nWR_CPU_r,       -- Connect to Z80 WR signal
        Z80_DATA_IN  => Z80_DATA_IN_INT,
        Z80_DATA_OUT => PS2_DATA_OUT,   -- Connect to Z80 data bus
        PS2_CLK      => sKB_CLOCK,        -- External pin
        PS2_DATA     => sKB_DATA        -- External pin
    );    

    LKB_CLOCK <= sKB_CLOCK;
    LKB_DATA <= sKB_DATA;

    --------------------------------------------------------------------------------
    -- UART 16550D Instantiation
    --------------------------------------------------------------------------------
    --------------------------------------------------------------------------------
   
    u_uart_translator : entity work.z80_to_gowin_16550_wrapper
    port map (
        -- Global Clocks & Resets
        CLK_FPGA         => CLK_IN,              -- Your 50MHz oscillator input
        CLK_Z80          => CLK_Z80_INT,          -- Your 4MHz Z80 system clock
        rst_high         => reset_a_sync,        -- Your active-high reset signal

        -- Z80 Hardware Bus Interface
        DEV_CS_N         => UART_nCS,            -- Active-LOW chip select from your decoder
        WRcpu_N          => nWR_CPU_r,              -- Active-LOW CPU write strobe
        RDcpu_N          => nRD_CPU_r,              -- Active-LOW CPU read strobe
        ADDR_BUS         => Z80_LA_BUS_INT(2 downto 0), -- Direct connection to bottom 3 address bits
        DATA_BUS_IN      => Z80_DATA_IN_INT,     -- Data lines coming out of the Z80 CPU
        DATA_BUS_OUT     => s_uart_data_out,     -- <--- Connect this to your internal read-mux databus!

        uart_idle        => z80_uart_idle,

        -- Physical Serial Interface (External Pins)
        sRXD             => hw_rx,                 -- To physical RX pin driving the FT232
        sTXD             => hw_tx,                 -- To physical TX pin driving the FT232
        sCTSn            => sCTS_N                 -- To physical hardware flow control pin
    ); 
       
    --CTS_N <= 'Z';--sCTS_N;--'0';
    sCTS_Int <='Z'; --this one goes to CTS_N eventually


    --****************************************************************
    -- i2c
    --------------------------------------------------------------------
    -- IP INSTANCE
    --------------------------------------------------------------------
    U1: entity work.F_I2C_MASTER_Top
        port map (
            I_CLK     => CLK_IN,
            I_RESETN  => nRESET,

            I_TX_EN   => i_tx_en,

            I_WADDR   => i_waddr,
            I_WDATA   => i_wdata,

            I_RX_EN   => i_rx_en,
            I_RADDR   => i_raddr,

            O_RDATA   => o_rdata,
            O_IIC_INT => o_int,

            SCL       => SCL,
            SDA       => SDA
        );

    i2c_data_out <= o_rdata;

    process(CLK_IN, nRESET)
    begin
        if nRESET = '0' then
            i2c_idle_cnt <= 0;
        elsif rising_edge(CLK_IN) then
            if LBUSACK_N = '0' then
                if i2c_idle_cnt /= I2C_IDLE_WAIT_CLKS then
                    i2c_idle_cnt <= i2c_idle_cnt + 1;
                end if;

            else
                i2c_idle_cnt <= 0;
            end if;

        end if;
    end process;

    z80_i2c_idle <= '1' when i2c_idle_cnt = I2C_IDLE_WAIT_CLKS else '0';

    -- Z80 pulse generator 
    process(CLK_IN, reset_n_sync2)
    begin
        if reset_n_sync2 = '0' then
            wr_sync1  <= '0';
            wr_sync2  <= '0';
            rd_sync1  <= '0';
            rd_sync2  <= '0';
            z80_tx_en <= '0';
            z80_rx_en <= '0';
        elsif rising_edge(CLK_IN) then
            wr_sync1 <= '1' when (I2C_CSn='0' and LWR_CPU_N='0') else '0';
            wr_sync2 <= wr_sync1;

            rd_sync1 <= '1' when (I2C_CSn='0' and L_RD_N='0') else '0';
            rd_sync2 <= rd_sync1;

            z80_tx_en <= wr_sync1 and not wr_sync2;
            z80_rx_en <= rd_sync1 and not rd_sync2;
        end if;
    end process; 


    arm_IsInControl <= '1' when arm_master='1' and arm_grant  = '1' else '0';

    --i2c multiplex
    -- Register interface mux: ARM or Z80 owns the IP
    i_tx_en <= arm_tx_en  when arm_IsInControl  = '1' else z80_tx_en;
    i_rx_en <= arm_rx_en  when arm_IsInControl  = '1' else z80_rx_en;
    i_waddr <= arm_addr   when arm_IsInControl  = '1' else Z80_LA_BUS_INT(2 downto 0);
    i_raddr <= arm_addr   when arm_IsInControl  = '1' else Z80_LA_BUS_INT(2 downto 0);
    i_wdata <= arm_wdata  when arm_IsInControl  = '1' else Z80_DATA_IN_INT;

    -- Interrupt to the ARM only while it owns the bus
    o_int_arm <= o_int and arm_IsInControl;

    -- UART multiplex
    -- TX Line (Must default to '1' when idle)
    TXD <= pico_tx when arm_IsInControl  = '1' else hw_tx;

    -- RX Routing to both
    hw_rx   <= RXD; --when arm_IsInControl  = '0' else '1';
    pico_rx <= RXD; --when arm_IsInControl  = '1' else '1';

  -------------------------------------------------------------------------------
    -- rv32 CPU Entity Instantiation
    -------------------------------------------------------------------------------
    u_cpu_top : entity work.cpu_top_level
        port map (
            -- Clock & Reset
            clk_in    => CLK_IN,
            resetn_in => nReset AND not Arm_Disable, --Arm Disable is '1' when esc is pressed on boot

            -- UART Hardware Pins
            uart_tx => pico_tx,
            uart_rx => pico_rx,

            -- I2C Hardware Pins
            i2c_tx_en   => arm_tx_en,
            i2c_rx_en   => arm_rx_en,
            i2c_addr    => arm_addr,
            i2c_wdata   => arm_wdata,
            i2c_rdata   => o_rdata,
            i2c_int     => o_int_arm, 

            --RV take control
            RV32Master => arm_master,
            RV32Grant  => arm_grant,       

            -- External Parallel SRAM / Flash Hardware Pins
            sram_addr => ext_sram_addr,
            sram_dq   => ext_sram_dq,
            sram_ce_n => ext_sram_ce_n,
            sram_oe_n => ext_sram_oe_n,
            sram_we_n => ext_sram_we_n,

            -- Control & Status
            START     => boot_start,
            DONE      => boot_done,

            -- Z80 Bus Arbitration
            BUSACK_N  => LBUSACK_n,
            BUSREQ_N  => ARM_busreq_n,

            -- FPGA Control Signals
            SystemSel => system_full,
            sCDT_Reg  => sCDT_Reg,
            sCDT_Regout  => sCDT_Regout_arm,
           
            dbg_cmd   => arm_dbg_cmd
        );

    --Arm_Grant  uart and i2c is clean
    process(CLK_IN, reset_n_sync2)
    begin
        if reset_n_sync2 = '0' then
            arm_grant <= '0';
        elsif rising_edge(CLK_IN) then
            if nRESET = '0' or arm_master = '0' then
                arm_grant <= '0';        
               elsif LBUSACK_n='0' then --was LBUSACK_n
                arm_grant <= '1';
            end if;
        end if;
    end process;
  


   -- sSDA <= SDA;
   -- sSCL <= SCL;
--    SDA <= '0' when i2c_sda_oe='1' else 'Z';    --sda_oe = 1 → drive SDA LOW
--    SCL <= '0' when i2c_scl_oe='1' else 'Z';    --scl_oe = 1 → drive SCL LOW

    --****************************************************************
    -- Video system

    -- ***************************************************************
    -- ** HDMI PHYSICAL LAYER (The Consumer) **
    -- ***************************************************************
    U_HDMI_PHY : entity work.hdmi_video_subsystem
        port map (
            CLK_PIXEL        => CLK_PIXEL_INT,
            CLK_TMDS         => CLK_TMDS_INT,
            nRESET           => reset_n_sync2,
            VIDEO_BUS_IN     => selected_video,  -- The multiplexed signal
            VIDEO_BUS_TIMING => video_timing,    -- Common timing fed back to all producers
            CKP => CKP, CKN => CKN,
            D0P => D0P, D0N => D0N,
            D1P => D1P, D1N => D1N,
            D2P => D2P, D2N => D2N
        );

    -- ***************************************************************
    -- ** INSTANTIATION: VIDEO PRODUCERS **
    -- ***************************************************************
    
    -- Producer A: The V80 Graphics Engine
    U_PRODUCER_V80 : entity work.video_system_v80
        port map (
            V_IN       => video_timing,
            V_OUT      => v80_bus_out,
            FPGA_CLK   => CLK_IN,
            Z80_CLK    => CLK_Z80_INT,
            Z80_WR_N   => nWR_CPU_r,
            Z80_ADDR   => Z80_LA_BUS_INT(3 downto 0),
            Z80_DATA   => Z80_DATA_IN_INT,
            REG_SEL_N  => '1', -- FOR OUT TO VIDEO CIRCUIT TO SET REGISTERS
            VRAM_DATA  => x"AA", -- Placeholder for VRAM connection
            VRAM_ADDR  => open,
            VDRegs     => DUMMY_VDREGS
        );



    
    
    -- ***************************************************************
    -- ** CHIP ENABLE AND EXTENDED ADDRESS PIN MAPPING **
    -- ***************************************************************
    DEV1 <= BADEV1; -- Z80's decoded output
    DEV2 <= BADEV2; -- Z80's decoded output

    SN_DSn <='0' WHEN BADEV1='0' AND BADEV2='1' ELSE '1'; --LAUD_CS_N


    -- Z80 CPU WAIT IMPLEMENTATION  
    -- no real Z80WAIT signal so we freeze the cpu
    -- TODO: BA_WAIT_N from systems make it work

    --L_WAIT_N <= BA_WAIT_N AND (OTHER SIGNALS) 
    

    --FREEZE the cpu  -- implement wait states  
    freeze_req <= '1' when (BA_WAIT_N = '0' or sNMI_HOLD_N = '0' or l_wait_n = '0') else '0';   

    process(CLK_IN, reset_n_sync2)
    begin
        if rising_edge(CLK_IN) then
            if reset_n_sync2 = '0' then
               freeze_latch <= '0';
            end if; -- here because the clock must run unless frozen

            -- Only change the freeze state while the Z80 clock is HIGH
            if CLK_Z80_INT = '1' then
                freeze_latch <= freeze_req;
            end if;

            -- Held high while frozen; otherwise follow the normal clock
            LCLOCK <= CLK_Z80_INT or freeze_latch;
        end if;
    end process;

--    process(CLK_IN,reset_n_sync2)   
--    begin   
--       if rising_edge(CLK_IN) then            
--             We want to run the clock only if NOT (Freeze Condition) 
--            if AM_CAPTURE='1' then -- for debugging if we want to freeze the cpu at an address
--                LCLOCK <= '1'; -- FREEZE: CPU stops mid-access
--            if (BA_WAIT_N = '0' or sNMI_HOLD_N = '0') then -- used for system/NMI map handoff wait states
--                LCLOCK <= '1'; -- FREEZE: CPU stops mid-access
--            elsif (l_wait_n = '0') then -- used for sn76489 sound chip
--                LCLOCK <= '1'; -- FREEZE: CPU stops mid-access
--            else
--                LCLOCK <= CLK_Z80_INT; -- RUN: Normal operation
--            end if;
--        end if; 
--    end process;

    
    -- wait states for the sn76489 
    process(CLK_IN, reset_n_sync2)
    begin
        if reset_n_sync2 = '0' then
            l_wait_n <= '1';
            wait_counter <= 0;
            state <= '0';
        elsif rising_edge(CLK_IN) then
            case state is
                when '0' => -- IDLE
                    l_wait_n <= '1';
                    if (SN_DSn = '0' AND LWR_CPU_N = '0') then
                        l_wait_n <= '0';    -- Trigger Wait State
                        wait_counter <= 240; -- Set counter (adjust based on your CLK_IN freq)
                        state <= '1';       -- Move to Wait state
                    end if;
                
                when '1' => -- WAITING
                    l_wait_n <= '0';
                    if wait_counter > 0 then
                        wait_counter <= wait_counter - 1;
                    else
                        l_wait_n <= '1';    -- Release CPU
                        state <= '0';       -- Return to Idle
                    end if;
            end case;
        end if;
    end process;





   -- capturedata <= '1' when BADEV1='1' and BADEV2='1' else '0';



----     1. Combine the Z80 control signals first for ch376
--    z80_strobe_raw <= '0' when (BADEV1='1' and BADEV2='1' and nIORQ_r='0' ) else '1'; 

--    process(CLK_IN)
--    begin
--        if rising_edge(CLK_IN) then
--            sync_reg1 <= z80_strobe_raw;
--            sync_reg2 <= sync_reg1;
--            sync_reg3 <= sync_reg2;
--            
----             Detect edge
--            if (sync_reg3 = '1' and sync_reg2 = '0') then
--                pulse_timer <= 7; -- Start a timer
--            elsif pulse_timer > 0 then
--                pulse_timer <= pulse_timer - 1;
--            end if;
--            
----             Signal is active as long as the timer is running
--            if pulse_timer > 0 then
--                write_event <= '1';
--            else
--                write_event <= '0';
--            end if;
--        end if;
--    end process;

--    process(CLK_IN, reset_n_sync2)
--    begin
--        if reset_n_sync2 = '0' then
--            write_count <= 0;
--            capturedata <= '0';
--            event_processed <= '0';
--        elsif rising_edge(CLK_IN) then
--            if write_event = '1' then
 ----                Only count if we haven't processed this specific pulse yet
--                if event_processed = '0' then
--                    if write_count < 0 then -- Change 2 to 6 to skip 6 writes
--                        write_count <= write_count + 1;
--                        event_processed <= '1'; -- Lock out further counts for this pulse
--                    else
--                        capturedata <= '1';
--                    end if;
--                end if;
--            else
----                 Pulse is gone, reset the lockout so we are ready for the next one
--                event_processed <= '0';
--            end if;
--        end if;
--    end process;
    --i2c_rd_n_s goes low to signal we can read the data
    --i2c_data_out_s to the data bus
      
                  


 -- C. Z80 Data Multiplexer (Determining which device drives the bus for a Z80 read)
    -- This internal signal selects the data to drive onto the tristate bus based on which chip enable is active.

    PROCESS(CLK_Z80_INT, reset_n_sync2) 
    BEGIN
        IF reset_n_sync2 = '0' THEN
            Z80_DATA_OUT_INT <= (others => 'Z');
        ELSIF rising_edge(CLK_Z80_INT) THEN
           Z80_DATA_OUT_INT <=         
                s_uart_data_out       when UART_nCS = '0' and nRD_CPU_r = '0' else -- UART read selected          
                PS2_DATA_OUT          when PS2_DSn ='0' and nRD_CPU_r = '0' else --ps/2 keyboard read
                VRAM_DATA_TO_CPU      when VRAM_CE_CPU_N = '0' and nRD_CPU_r = '0' else   -- VRAM selected
                clk_reg_out           when nCLK_SEL='0' and nRD_CPU_r = '0' else
                i2c_data_out          when I2C_CSn ='0' and nRD_CPU_r = '0' else
                sDataout              when sIsDout ='0' and nRD_CPU_r = '0' else --system specific dataout to z80                
                system_full           when master_out.SYS_CS_N ='0' and nRD_CPU_r = '0' else
                sMMUBank              when sMMURD='0' else
                (others => 'Z');                           -- Default if no device is selected for read
        END IF;
    END PROCESS;
         
    sEnableDataOut <= '1' when flash_prog='0' 
           else '0' when ( UART_nCS = '0' or PS2_DSn ='0' or VRAM_CE_CPU_N = '0' or nCLK_SEL='0' or I2C_CSn ='0' or sIsDout ='0' or master_out.SYS_CS_N ='0' or sMMURD = '0') and nRD_CPU_r = '0'--add i2c when it works
           else '1';

     -- Determine the raw bank selection based on the address bus
    with Z80_LA_BUS_INT(15 downto 13) select
        sMMUBank_raw <= sBANK0_PAGE  when "000",
                        sBANK1_PAGE  when "001",
                        sBANK2_PAGE  when "010",
                        sBANK3_PAGE  when "011",
                        sBANK4_PAGE  when "100",
                        sBANK5_PAGE  when "101",
                        sBANK6_PAGE  when "110",
                        sBANK7_PAGE  when "111",
                        sBANK0_PAGE  when others;
    sMMURD <= '0' when MASTER_OUT.MMU_nMAP_RD_N = '0' else '1';
    sMMUBank <= sMMUBank_raw when sMMURD = '0' else (others => '1');


--------- Z80 BUS ---
    
    L_RD_N <= ext_sram_oe_n when ext_sram_ce_n='0' 
          else sotsigs_out.MEM_RD when LBUSACK_N='0' and sotsigs_out.MEM_Access='1'     
          else 'Z'; --arm cpu can read 

    LWR_N <= 'Z' when flash_prog='0' else SRAM_WR_N_INT; --FlRam and Sram control tristate when flashing
    SRAM_WR_N_INT <=
      CLEAR_WE_N when CLEAR_BUSY = '1' else
      ext_sram_we_n when ext_sram_ce_n = '0' else
      not sotsigs_out.MEM_RD when LBUSACK_N='0' and sotsigs_out.MEM_Access='1' else --MEM_RD='1' means write
      LWR_CPU_N when NB_CPM='1' and NB_EXP='0' and L_MREQ_N='0' and Z80_In_raw.Z80_ADDR_raw>=x"9C00"  and Z80_In_raw.Z80_ADDR_raw<x"A000" else
      MMU_WR;

    
    -- A. Chip Enables to Physical Pins
    LRAMEN3_N <= '1' when flash_prog = '0' 
        else '0' when CLEAR_BUSY = '1' 
        else '0' when (ext_sram_ce_n = '0' and boot_done='1')   --usually rv32 access the sram 
        else '0' when LBUSACK_N='0' and sotsigs_out.MEM_Access='1' and sotsigs_out.MEM_SRAM='1'
        else MMU_nCE0; -- 1MB SRAM
    LRAMEN2_N <= '0' when flash_prog = '0'
        else '1' when CLEAR_BUSY = '1' 
        else '0' when (ext_sram_ce_n = '0' and boot_done='0')   -- when booting enable flashram
        else '0' when LBUSACK_N='0' and sotsigs_out.MEM_Access='1' and sotsigs_out.MEM_SRAM='0'
        else MMU_nCE1; -- 512Kb Flash RAM    
    
    ext_sram_dq <= LD7 & LD6 & LD5 & LD4 & LD3 & LD2 & LD1 & LD0 when ext_sram_oe_n='0' else (others=>'Z'); --for rv32 reading from ext ram
    --if we want to write we should use the mux and add support

    
    

    -- Data Bus (LD0-LD7) Tristate output
    -- Data is driven when Z80_DATA_OE is asserted (TBD logic)
    LD7 <= CLEAR_DATA(7)        when CLEAR_BUSY = '1' else
           Z80_DATA_OUT_INT(7)  when (nRD_CPU_r = '0' and sEnableDataOut = '0') else
           sDataout(7)          when (sotsigs_out.MEM_RD = '1' and  LBUSACK_N='0' and sotsigs_out.MEM_Access='1') else
           'Z';
    LD6 <= CLEAR_DATA(6) when CLEAR_BUSY = '1' else
           Z80_DATA_OUT_INT(6) when (nRD_CPU_r = '0' and sEnableDataOut = '0')  else
           sDataout(6)          when (sotsigs_out.MEM_RD = '1' and  LBUSACK_N='0' and sotsigs_out.MEM_Access='1') else
           'Z';
    LD5 <= CLEAR_DATA(5) when CLEAR_BUSY = '1' else
           Z80_DATA_OUT_INT(5) when (nRD_CPU_r = '0' and sEnableDataOut = '0') else
           sDataout(5)          when (sotsigs_out.MEM_RD = '1' and  LBUSACK_N='0' and sotsigs_out.MEM_Access='1') else
           'Z';
    LD4 <= CLEAR_DATA(4) when CLEAR_BUSY = '1' else
           Z80_DATA_OUT_INT(4) when (nRD_CPU_r = '0' and sEnableDataOut = '0') else
           sDataout(4)          when (sotsigs_out.MEM_RD = '1' and  LBUSACK_N='0' and sotsigs_out.MEM_Access='1') else
           'Z';
    LD3 <= CLEAR_DATA(3) when CLEAR_BUSY = '1' else
           Z80_DATA_OUT_INT(3) when (nRD_CPU_r = '0' and sEnableDataOut = '0') else
           sDataout(3)          when (sotsigs_out.MEM_RD = '1' and  LBUSACK_N='0' and sotsigs_out.MEM_Access='1') else
           'Z';
    LD2 <= CLEAR_DATA(2) when CLEAR_BUSY = '1' else
           Z80_DATA_OUT_INT(2) when (nRD_CPU_r = '0' and sEnableDataOut = '0') else
           sDataout(2)          when (sotsigs_out.MEM_RD = '1' and  LBUSACK_N='0' and sotsigs_out.MEM_Access='1') else
           'Z';
    LD1 <= CLEAR_DATA(1) when CLEAR_BUSY = '1' else
           Z80_DATA_OUT_INT(1) when (nRD_CPU_r = '0' and sEnableDataOut = '0') else
           sDataout(1)          when (sotsigs_out.MEM_RD = '1' and  LBUSACK_N='0' and sotsigs_out.MEM_Access='1') else
           'Z';
    LD0 <= CLEAR_DATA(0) when CLEAR_BUSY = '1' else
           Z80_DATA_OUT_INT(0) when (nRD_CPU_r = '0' and sEnableDataOut = '0') else
           sDataout(0)          when (sotsigs_out.MEM_RD = '1' and  LBUSACK_N='0' and sotsigs_out.MEM_Access='1') else
           'Z';
    
    -- Address Bus (LA0-LA15) Tristate output
    -- Normally passive: Z80 is the address master.
    -- During SRAM page clear, FPGA  drives A0-A12.
    -- NEO rv32 can access memory A0-A19
    -- Systems on FPGA can access memory A0-A19

    OUT_ADDR <= CLEAR_ADDR when CLEAR_BUSY = '1'
           else ext_sram_addr when ext_sram_ce_n = '0'
           else sotsigs_out.MEM_Addr when LBUSACK_N='0' and sotsigs_out.MEM_Access='1'
           else (others => 'Z');
    OUT_ADDR_ENB <= '1' when CLEAR_BUSY = '1' or ext_sram_ce_n = '0' or (LBUSACK_N='0' and sotsigs_out.MEM_Access='1') 
               else '0';

    LA0 <= OUT_ADDR(0) when OUT_ADDR_ENB = '1' else 'Z';
    LA1 <= OUT_ADDR(1) when OUT_ADDR_ENB = '1' else 'Z';
    LA2 <= OUT_ADDR(2) when OUT_ADDR_ENB = '1' else 'Z';
    LA3 <= OUT_ADDR(3) when OUT_ADDR_ENB = '1' else 'Z';
    LA4 <= OUT_ADDR(4) when OUT_ADDR_ENB = '1' else 'Z';
    LA5 <= OUT_ADDR(5) when OUT_ADDR_ENB = '1' else 'Z';
    LA6 <= OUT_ADDR(6) when OUT_ADDR_ENB = '1' else 'Z';
    LA7 <= OUT_ADDR(7) when OUT_ADDR_ENB = '1' else 'Z';
    LA8 <= OUT_ADDR(8) when OUT_ADDR_ENB = '1' else 'Z';
    LA9 <= OUT_ADDR(9) when OUT_ADDR_ENB = '1' else 'Z';
    LA10 <= OUT_ADDR(10) when OUT_ADDR_ENB = '1' else 'Z';
    LA11 <= OUT_ADDR(11) when OUT_ADDR_ENB = '1' else 'Z';
    LA12 <= OUT_ADDR(12) when OUT_ADDR_ENB = '1' else 'Z';

    -- LA13-LA15 are NOT part of the 20-bit SRAM address
    -- EA13-EA19 are separate extended address pins.
    LA13 <= 'Z';
    LA14 <= 'Z';
    LA15 <= 'Z';

    -- MMU Extended Address
    -- Normally driven by MMU.
    -- During SRAM page clear, FPGA drives the selected page.
    -- also neorv32 and any system on the fpga can access any page

    EA19 <= OUT_ADDR(19) when OUT_ADDR_ENB = '1' else
            'Z' when flash_prog = '0' else
            MMU_EA_INT(19);
    EA18 <= OUT_ADDR(18) when OUT_ADDR_ENB = '1' else
            'Z' when flash_prog = '0' else
            MMU_EA_INT(18);
    EA17 <= OUT_ADDR(17) when OUT_ADDR_ENB = '1' else
            'Z' when flash_prog = '0' else
            MMU_EA_INT(17);
    EA16 <= OUT_ADDR(16) when OUT_ADDR_ENB = '1' else
            'Z' when flash_prog = '0' else
            MMU_EA_INT(16);
    EA15 <= OUT_ADDR(15) when OUT_ADDR_ENB = '1' else
            'Z' when flash_prog = '0' else
            MMU_EA_INT(15);
    EA14 <= OUT_ADDR(14) when OUT_ADDR_ENB = '1' else
            'Z' when flash_prog = '0' else
            MMU_EA_INT(14);
    EA13 <= OUT_ADDR(13) when OUT_ADDR_ENB = '1' else
            'Z' when flash_prog = '0' else
            MMU_EA_INT(13);

    -- F. Placeholder: Audio Mux Select
--    LAUDMUX_SEL <= '0'; -- Default to one channel for now

    -- ***************************************************************
    -- ** STRUCTURALLY CLEAN CLOCK-ENABLE LATCH                     **
    -- ***************************************************************
    process(CLK_IN) -- Keep the rock-solid global system clock here
    begin 
        if rising_edge(CLK_IN) then
            if reset_n_sync2 = '0' then
                flash_prog <= '1'; -- Default boot state            
            -- Use the trigger as a condition inside the clock domain
            elsif nmi_triggered = '1' then 
                flash_prog <= '0'; -- Latches high cleanly on the next clock tick!
            end if; 
        end if;
    end process;

    LBUSREQ_N <= '0' when flash_prog='0' and sTools_Act='0' 
            else '0' when CLEAR_BUSREQ_N = '0'    
            else '0' when ARM_busreq_n = '0'
            else '0' when arm_master ='1' --for i2c
            else '0' when sotsigs_out.MEM_Access='1' -- system on fpga request
            else '1'; -- Low to force Z80 into Tristate (Bus Acknowledgment requested)
    nmi_input_clean <= L_NMI_N;
    L_NMI_N <= '0' when fpga_drive_nmi_low = '1' else 'Z';

    fpga_drive_nmi_low <= not sNMI_NMI_n; 

end structural;