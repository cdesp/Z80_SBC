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
       -- All Z80 inputs bundled together
        Z80_In_raw          : IN  t_z80_to_sys_raw;
        Z80_In              : IN  t_z80_to_system;
        -- All system outputs bundled together
        Z80_Out             : OUT t_system_to_z80;
        -- Other signals
        OTSigs_in           : IN t_ot_sigs_to_system;
        OTSigs_out          : OUT t_ot_sigs_from_system;
        -- Video registers
        VDRegs_out          : OUT t_video_regs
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
signal COPCTL :  std_logic_vector(8-1 downto 0);    
signal COPCTL2 :  std_logic_vector(8-1 downto 0);  --COP STATUS
signal COPCMD :  std_logic_vector(8-1 downto 0);    --COP COMMAND
signal ENABLEREG :  std_logic_vector(8-1 downto 0);
signal VIDCTRsig :  std_logic_vector(8-1 downto 0);
signal staddr :  std_logic_vector(8-1 downto 0);
Signal svideo9:std_logic:='0'; 
Signal CLRCOP:std_logic:='1';                      --
Signal CLRCOPnxt:std_logic:='1'; 
Signal CLRFRM:std_logic:='1';                      --
Signal INTEN:std_logic:='1';    
Signal NBEN:std_logic:='1';                       --
signal COPcount : std_logic_vector(7 DOWNTO 0);      -- counter to receive bytes for cop (lcd)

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
signal s_13ms_ce : std_logic;
signal COPReady  : std_logic;


CONSTANT MAINCLOCK:INTEGER :=12; --CHANGE IT ON CPU_OSC.VHD ALSO

signal io_strobe : std_logic;
signal sVideo9_pre : std_logic;

-- Keyboard & Cassette internal signals
signal ps2_rd_req_sig : std_logic;
signal ps2_data_byte  : std_logic_vector(7 downto 0);
signal key_byte_sig   : std_logic_vector(7 downto 0);
signal key_avail_sig  : std_logic;
signal key_taken_sig  : std_logic;
signal KBintReal      : std_logic := '0'; --for regular NB keyboard interrupt
type t_kbd_state is (KBD_NOKEY, KBD_SIGKEY, KBD_RMKEY, KBD_SEND);
signal KBStatus       : t_kbd_state := KBD_NOKEY;
signal KBDOUT   : std_logic_vector(7 downto 0);
type port_state_t is (PORT_IDLE, PORT_RD6, PORT_WR6);--port 6 state
signal port_state : port_state_t := PORT_IDLE;

type KB_FSM_TYPE is (
    KB_IDLE,
    KB_WAIT_E227,
    KB_WAIT_E280,
    KB_WAIT_E285,
    KB_WAIT_REMOVE
);

signal KB_FSM : KB_FSM_TYPE := KB_IDLE;

-- Architecture declarative part (NBTAB constant unchanged from before)
type t_nbtab is array (0 to 127) of integer range 0 to 255;
constant NBTAB : t_nbtab := (
    0,0,0,0,0,0,0,0,0,0,                    --   0-  9
    0,0,0,36+128,0,0,0,0,0,0,               --  10- 19
    0,14,9,0,0,0,60,45,46,13,               --  20- 29
    8,0,0,58,59,44,12,6,7,0,                --  30- 39
    0,15,57,43,10,11,5,0,0,52,              --  40- 49
    56,41,42,37,4,0,0,0,53,51,              --  50- 59
    35,3,19,0,0,54,62,36,38,21,             --  60- 69
    20,0,0,55,47,39,40,26,28,0,             --  70- 79
    0,0,67,0,86,27,0,0,0,0,                 --  80- 89
    30,0,0,0,0,0,0,0,0,0,                   --  90- 99
    0,0,64,0,0,26+128,0,2,63,0,             -- 100-109
    0,0,61,37+128,34,0,18,50,31,25,         -- 110-119
    0,29,7,28,24,20,0,0                     -- 120-127
);

-- ASCII -> NewBrain code (+64 SHIFT, +128 CTRL, +192 GRAPH), indices 0..127
constant NBRSTAB : t_nbtab := (
    0,61,18+64,18,2,0,64,0,64,27+128,                                 --   0-  9
    34,50,0,30,0,0,0,0,0,0,                                          --  10- 19
    0,0,0,0,0,0,0,31,28+128,29+128,                                   --  20- 29
    0,0,15,9+64,8+64,7+64,6+64,5+64,0,3+64,                           --  30- 39
    22,23,24,29,54,28,55,47,21,9,                                     --  40- 49
    8,7,6,5,4,3,19,20,40+64,40,                                       --  50- 59
    54+64,27,55+64,47+64,0,46+64,56+64,58+64,44+64,12+64,             --  60- 69
    43+64,42+64,41+64,36+64,51+64,62+64,39+64,53+64,52+64,38+64,      --  70- 79
    26+64,14+64,11+64,45+64,10+64,35+64,57+64,13+64,59+64,37+64,      --  80- 89
    60+64,22+64,92,23+64,29+64,0,0,46,56,58,                          --  90- 99
    44,12,43,42,41,36,51,62,39,53,                                    -- 100-109
    52,38,26,14,11,45,10,35,57,13,                                    -- 110-119
    59,37,60,0,0,0,0,0                                                -- 120-127
);



-- Cassette state machine & signals
type t_cass_state is (CASS_IDLE, CASS_START_LOAD, CASS_START_LOAD_END, CASS_IN_PENDING, CASS_IN_PENDING_END, CASS_IN_ACK, CASS_IN_DATA_GET, CASS_IN_DATA_GET1, CASS_IN_DATA_GET2, CASS_IN_DATA_GET3, CASS_IN_DATA, CASS_IN_DONE, CASS_OUT_PENDING, CASS_OUT_ACK, CASS_OUT_DATA);
signal cass_state : t_cass_state := CASS_IDLE;
signal cassette_data_byte : std_logic_vector(7 downto 0) := (others => '0');
signal cassette_active_vector : std_logic_vector(7 downto 0) := x"00";
signal cass_byte : std_logic_vector(7 downto 0) := (others => '0');
signal cass_addr : std_logic_vector(19 downto 0);
constant cass_Start_Page: std_logic_vector(7 downto 0) := x"1A"; --starting page in ram File is saved
signal cass_page_offset : unsigned(19 downto 0);
signal prvTapeLoaded : std_logic := '0';
signal sByteSet  : std_logic := '0';
signal sBlockEnd : std_logic := '0';
signal sTapeEnd : std_logic := '0';
signal sEjectTape : std_logic := '0';
signal sStreamReset : std_logic := '0';
signal onLoading  : std_logic := '0';
signal newCOPCMD :  std_logic_vector(8-1 downto 0);  --cop command to the cop via out 6
signal ISCMD :  std_logic_vector(8-1 downto 0); --interrupt service command from cop via in 6
signal IS_CassErr  : std_logic := '0';
signal start_pend  : std_logic := '0';
signal isMotorOn  : std_logic := '0';
constant START_DELAY_CLKS : std_logic_vector(16-1 downto 0) := x"C350"; --50000
signal start_delay : std_logic_vector(16-1 downto 0);


--NB Versions
signal NB_patched: std_logic :='0';

--DEBUG
Signal capture: std_logic :='1';

--memory access
signal nbMemAccess: std_logic := '0';
signal nbMemRD    : std_logic := '0';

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
    cass_page_offset <= resize(unsigned(cass_Start_Page), 20) sll 13;-- starting address in RAM for cassette data
    
    Z80_Out.Z80_BUSREQ_N <= '1';


    process(all)
        variable v_out : t_ot_sigs_from_system;
    begin
        v_out := C_OT_SIGS_DEFAULT;
        v_out.SYS_SEL := OTSigs_in.SYS_SEL;
        --to get another key from ps/2 keyboard
        v_out.PS2_KEYB_READ := ps2_rd_req_sig;
        v_out.MEM_Access := nbMemAccess;
        v_out.MEM_Addr := cass_addr;
        v_out.MEM_RD := nbMemRD;
        if sEjectTape='1' then
          v_out.TapeReg(0) := '0'; -- tape finished eject
        end if;    
        OTSigs_out <= v_out;
    end process;


    Datain <= Z80_In.Z80_Data;
    nIORQin <= Z80_In.Z80_IORQ_N;
    nWRin   <= Z80_In.Z80_WR_N;
    nRDin   <= Z80_In.Z80_RD_N;
    ADDRin  <= Z80_IO_ADDR;
    kbintIN <= OTSigs_in.PS2_BT_Avail;
 --   kbData  <= OTSigs_in.PS2_DATA; --not needed
    MYCPUCLK <= CLK;
    cpu_speed <= to_integer(unsigned(otsigs_in.CPU_SPEED));

    Z80_out.isDOut  <= outputData;
    Z80_out.DataOut <= DATAout;

 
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
 

     --------------------------------------------------------------------------------
    -- NewBrain PS/2 Keyboard Translator 
    --------------------------------------------------------------------------------
     process(CLK_FPGA, nRESET, NB_PATCHED)
        type t_ps2_state is (IDLE, DECODE_BYTE);
        variable dec_state     : t_ps2_state := IDLE;
        variable release_flag  : std_logic := '0';
        variable extended_flag : std_logic := '0';
        variable cur_byte      : std_logic_vector(7 downto 0);

        variable shift_st      : std_logic := '0';
        variable ctrl_st       : std_logic := '0';
        variable graph_st      : std_logic := '0';

        variable nb_code       : integer range 0 to 255;
        variable code_vec      : std_logic_vector(7 downto 0);
        variable mod_bits      : std_logic_vector(1 downto 0);
        variable ascii : integer range 0 to 255; 
        variable nb_byte : std_logic_vector(7 downto 0);
        variable skip_cnt : integer range 0 to 7 := 0;


       -- PS/2 set 2 scancode -> ASCII (US layout); 0 = no printable character
        function ps2_ascii(sc : std_logic_vector(7 downto 0); sh : std_logic) return integer is
            variable n, s : character := NUL;
        begin
            case sc is
                when X"0E" => n := '`';  s := '~';
                when X"16" => n := '1';  s := '!';
                when X"1E" => n := '2';  s := '@';
                when X"26" => n := '3';  s := '#';
                when X"25" => n := '4';  s := '$';
                when X"2E" => n := '5';  s := '%';
                when X"36" => n := '6';  s := '^';
                when X"3D" => n := '7';  s := '&';
                when X"3E" => n := '8';  s := '*';
                when X"46" => n := '9';  s := '(';
                when X"45" => n := '0';  s := ')';
                when X"4E" => n := '-';  s := '_';
                when X"55" => n := '=';  s := '+';
                when X"5D" => n := '\';  s := '|';
                when X"15" => n := 'q';  s := 'Q';
                when X"1D" => n := 'w';  s := 'W';
                when X"24" => n := 'e';  s := 'E';
                when X"2D" => n := 'r';  s := 'R';
                when X"2C" => n := 't';  s := 'T';
                when X"35" => n := 'y';  s := 'Y';
                when X"3C" => n := 'u';  s := 'U';
                when X"43" => n := 'i';  s := 'I';
                when X"44" => n := 'o';  s := 'O';
                when X"4D" => n := 'p';  s := 'P';
                when X"54" => n := '[';  s := '{';
                when X"5B" => n := ']';  s := '}';
                when X"1C" => n := 'a';  s := 'A';
                when X"1B" => n := 's';  s := 'S';
                when X"23" => n := 'd';  s := 'D';
                when X"2B" => n := 'f';  s := 'F';
                when X"34" => n := 'g';  s := 'G';
                when X"33" => n := 'h';  s := 'H';
                when X"3B" => n := 'j';  s := 'J';
                when X"42" => n := 'k';  s := 'K';
                when X"4B" => n := 'l';  s := 'L';
                when X"4C" => n := ';';  s := ':';
                when X"52" => n := ''';  s := '"'; --"
                when X"1A" => n := 'z';  s := 'Z';
                when X"22" => n := 'x';  s := 'X';
                when X"21" => n := 'c';  s := 'C';
                when X"2A" => n := 'v';  s := 'V';
                when X"32" => n := 'b';  s := 'B';
                when X"31" => n := 'n';  s := 'N';
                when X"3A" => n := 'm';  s := 'M';
                when X"41" => n := ',';  s := '<';
                when X"49" => n := '.';  s := '>';
                when X"4A" => n := '/';  s := '?';
                when X"29" => n := ' ';  s := ' ';
                when others => null;
            end case;
            if sh = '1' then
                return character'pos(s);
            else
                return character'pos(n);
            end if;
        end function;


    begin
        if nRESET = '0' or  NB_PATCHED='1' then
            dec_state      := IDLE;
            release_flag   := '0';
            extended_flag  := '0';
            shift_st       := '0';
            ctrl_st        := '0';
            graph_st       := '0';
            ps2_rd_req_sig <= '0';
            key_avail_sig  <= '0';
            key_byte_sig   <= (others => '0');
            KB_Stop        <= '0';
        elsif rising_edge(CLK_FPGA) then
            ps2_rd_req_sig <= '0';

            if key_taken_sig = '1' then
                key_avail_sig <= '0';
            end if;

            case dec_state is
                when IDLE =>
                    if OTSigs_in.PS2_BT_Avail = '1' then
                        ps2_data_byte  <= OTSigs_in.PS2_DATA;
                        ps2_rd_req_sig <= '1';
                        dec_state      := DECODE_BYTE;
                    end if;

                when DECODE_BYTE =>
                    cur_byte := ps2_data_byte;

                    if skip_cnt > 0 then                       -- swallowing Pause/Break sequence
                        skip_cnt := skip_cnt - 1;
                        if skip_cnt = 0 then
                            KB_Stop <= '0';                    -- Pause has no release code
                        end if;

                    elsif cur_byte = X"E1" then                -- Pause/Break prefix
                        skip_cnt := 7;                         -- 14 77 E1 F0 14 F0 77 follow
                        KB_Stop  <= '1';
                        key_byte_sig  <= x"19";                -- NewBrain key 25
                        key_avail_sig <= '1';

                    elsif cur_byte = X"E0" then
                        extended_flag := '1';

                    elsif cur_byte = X"F0" then
                        release_flag := '1';

                    else
                        if graph_st = '1' then
                            mod_bits := "11";
                        else
                            mod_bits := ctrl_st & shift_st;    -- bit7=CTRL, bit6=SHIFT
                        end if;

                        if extended_flag = '1' and (cur_byte = X"69" or cur_byte = X"7E") then --End / Ctrl+Break (E0 69 and E0 7E):
                            KB_Stop <= not release_flag;       -- End or Ctrl+Break = STOP
                            if release_flag = '0' then             -- key 25 only on press
                                key_byte_sig  <= x"19";
                                key_avail_sig <= '1';
                            end if;

                        else
                            case cur_byte is
                                when X"12" | X"59" =>          -- Shift
                                    if extended_flag = '0' then
                                        shift_st := not release_flag;
                                    end if;
                                when X"14" =>                  -- Ctrl
                                    ctrl_st  := not release_flag;
                                when X"11" =>                  -- Alt = Graphics
                                    graph_st := not release_flag;
                                when X"76" =>                  -- ESC -> NewBrain ESC (31)
                                    if release_flag = '0' then
                                        key_byte_sig  <= std_logic_vector(to_unsigned(31, 8)) or (mod_bits & "000000");
                                        key_avail_sig <= '1';
                                    end if;
                                when others =>
                                    if release_flag = '0' and cur_byte(7) = '0' then
                                        ascii := 0;
                                        if extended_flag = '0' and ctrl_st = '0' and graph_st = '0' then
                                            ascii := ps2_ascii(cur_byte, shift_st);
                                        end if;

                                        if ascii /= 0 then
                                            nb_code  := NBRSTAB(ascii);
                                            mod_bits := "00";  -- already inside the table value
                                        else
                                            nb_code := NBTAB(to_integer(unsigned(cur_byte(6 downto 0))));
                                        end if;

                                        if nb_code /= 0 then
                                            nb_byte       := std_logic_vector(to_unsigned(nb_code, 8));
                                            key_byte_sig  <= nb_byte or (mod_bits & "000000");
                                            key_avail_sig <= '1';
                                        end if;
                                    end if;
                            end case;
                        end if;

                        release_flag  := '0';
                        extended_flag := '0';
                    end if;

                    dec_state := IDLE;

                when others =>
                    dec_state := IDLE;
            end case;
        end if;
    end process;

    process (MYCPUCLK, nRESET)
        variable in6Active : boolean := false;
    begin
        if nRESET = '0' then
            KB_FSM <= KB_IDLE;
            KBSTATUS <= KBD_NOKEY;
            KBintReal <= '1';
            key_taken_sig <= '0';
            in6Active := false;

        elsif rising_edge(MYCPUCLK) then

            key_taken_sig <= '0';

            if NB_PATCHED = '1' then
                KB_FSM <= KB_IDLE;
                KBSTATUS <= KBD_NOKEY;
                KBintReal <= '1';
                in6Active := false;

            else

                if nIORQin = '0' and nRDin = '0' and ADDRin = x"06" then
                    in6Active := true;
                end if;

                if in6Active and nIORQin = '1' then
                    in6Active := false;

                    case KB_FSM is

                        when KB_IDLE =>
                            if key_avail_sig = '1' then
                                KBSTATUS <= KBD_NOKEY;
                                KBintReal <= '0';
                                KB_FSM <= KB_WAIT_E227;
                            end if;

                        when KB_WAIT_E227 =>
                            KBSTATUS <= KBD_SIGKEY;
                            KB_FSM <= KB_WAIT_E280;

                        when KB_WAIT_E280 =>
                            KBSTATUS <= KBD_SEND;
                            KB_FSM <= KB_WAIT_E285;

                        when KB_WAIT_E285 =>
                            KBSTATUS <= KBD_RMKEY;
                            KB_FSM <= KB_WAIT_REMOVE;

                        when KB_WAIT_REMOVE =>
                            KBSTATUS <= KBD_NOKEY;
                            KBintReal <= '1';
                            key_taken_sig <= '1';
                            KB_FSM <= KB_IDLE;

                    end case;
                end if;
            end if;
        end if;
    end process;
 
    NB_Patched <= '0' when (OTSigs_in.SYS_SUBTYPE/="0000" AND OTSigs_in.SYS_SUBTYPE/="0100") else '1';

    PROCESS (CLK_FPGA, nRESET) -- was cpu clock 
    BEGIN
        IF nRESET='0' THEN
            INTEN      <= '1';
            NBEN       <= '1';
            CLRCOP     <= '1';
            CLRKBD     <= '1';
            CLRCOPnxt  <= '1';
            CLRKBDnxt  <= '1';
            COPCMD     <= COP_NULLCOM;            
            COPcount   <= x"00";
            dispbuff_idx <= 0;
            COPCTL      <= x"00";
        ELSIF rising_edge(CLK_FPGA) THEN

            -----------------------------------------------------------------
            -- Port E0
            -----------------------------------------------------------------
            IF NB_Patched='0' THEN --IF NOT PATCHED
                INTEN <= '0';  --ENABLE INTERRUPTS FOR COP AND CLK
                NBEN  <= '0';  --NEWBRAIN IS ENABLED
            ELSIF nIORQin='0' AND nWRin='0' AND ADDRin=x"E0"   THEN  --only for the patched cdesp newbrain
                INTEN <= DATAIN(0);
                NBEN  <= DATAIN(1);
            END IF;

            -----------------------------------------------------------------
            -- Delay clear signals one clock
            -----------------------------------------------------------------
            IF nIORQin='1' THEN
                CLRCOP <= CLRCOPnxt;
                CLRKBD <= CLRKBDnxt;
            END IF;

            CLRCOPnxt <= '1';

            IF nIORQin='0' AND nWRin='0' AND
               ADDRin=x"06" AND DATAIN=x"D0" THEN
                CLRCOPnxt <= '0';
            END IF;

            CLRKBDnxt <= '1';

            IF nIORQin='0' AND nRDin='0' AND
               ADDRin=x"06" THEN
                CLRKBDnxt <= '0';
            END IF;

            -----------------------------------------------------------------
            -- Enable register
            -----------------------------------------------------------------
            IF nIORQin='0' AND nWRin='0' AND ADDRin=x"07" THEN
                NBEN <= '0';
                ENABLEREG <= DATAIN;
            END IF;


            capture <='1';
            -----------------------------------------------------------------
            -- Video registers
            -----------------------------------------------------------------
            IF nIORQin='0' AND nWRin='0' THEN

                CASE ADDRin IS

                    WHEN x"08" =>
                        sVideo9 <= '1';
                        sVideo9_pre <= '1';
                        STADDR <= DATAIN;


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
            
            if onloading='0' and sBlockEnd='1' then
              COPCMD <= COP_NULLCOM;
            end if;

        END IF;
    END PROCESS;

   Cass_Strm : entity work.cassette_stream_parser 
        port map (
            clk => CLK_FPGA,
            rst => sStreamReset,
            byteset => sByteSet,
            cassbyte => cassette_data_byte,
            at_trailer => sBlockEnd,
            Last_Block => sTapeEnd
    );
    


   -- Run COP and Keyboard Interrupt Management
    process (CLK_FPGA, nRESET, OTSigs_in, cass_page_offset) --was MYCPUCLK
    begin
        if nRESET = '0' then
            KBint   <= '1'; --for Patched roms
            KBcount <= (others => '0');           
            cass_state  <= CASS_IDLE;
            cassette_active_vector <= x"00";            
            prvTapeLoaded <= '0';
            nbMemAccess <= '0';
            nbMemRD <= '0';
            sByteSet <='0';
            cass_addr <= std_logic_vector(cass_page_offset); --reset tape addr 
            sStreamReset <= '1'; -- reset the stream too
            onLoading <= '0';
            newCOPCMD <= x"00";
            ISCMD <= x"00";
            sEjectTape <= '0'; 
            IS_CassErr <= '0';   
            start_pend <= '0';
            isMotorOn  <= '0';
        elsif rising_edge(CLK_FPGA) then
            sStreamReset <= '0';           
            prvTapeLoaded <= OTSigs_in.TapeReg(0);

            if OTSigs_in.TapeReg(0) = '1' and prvTapeLoaded = '0' then -- when new tape is loaded 
               --newtape loaded
               cass_addr <= std_logic_vector(cass_page_offset); --reset tape addr 
               sByteSet <='0';
               sStreamReset <= '1'; 
               cassette_active_vector <= x"00"; 
               onLoading <= '0'; 
               newCOPCMD <= x"00";
               sEjectTape <= '0'; 
               IS_CassErr <= '0'; 
               start_pend <= '0';    
               isMotorOn <= '0';    
            elsif sBlockEnd = '1' and cass_state=CASS_IDLE  then -- only when the last byte is delivered 
                start_pend <= '0';    
                isMotorOn <= '0';    
                cass_addr <= cass_addr + 9;
                sStreamReset <= '1'; --this set block end to 0
                cassette_active_vector <= x"00";    
                onLoading <= '0';
                newCOPCMD <= x"00";                
                if sTapeEnd='1' then
                   sEjectTape <= '1';
                end if;
            end if;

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

            -- Cassette State Machine & COP Interface Handshake
            case cass_state is
                when CASS_IDLE =>
                      if sBlockEnd='0' then
                        if COPCMD = x"8C" and start_pend='0' then
                            if sEjectTape='1' then
                                IS_CassErr <= '1';
                            else
                                start_pend  <= '1';
                                start_delay <= (others => '0');
                                isMotorOn <= '0';
                            end if;
                        elsif COPCMD = x"D0" and start_pend='1' then -- is should return regint
                           isMotorOn <= '1';
                        elsif  COPCMD= X"8C" and isMotorOn = '1' then   -- here goes when copcmd=x"8c" and start_pend ='1' so after delivering the regint
                            start_pend <= '0';
                            cass_state <= CASS_START_LOAD;
                            onLoading  <= '1';  -- only cassin returns from this point on                              
                            cassette_active_vector <= COPCMD;
                        end if;
                      end if;

                when CASS_START_LOAD => --wait for next in then proceed -- block load?                                     
                    if nIORQin = '0' and nRDin = '0' and ADDRin = x"06" then -- e227 in
                        cass_state <= CASS_START_LOAD_END;
                    end if;  

                when CASS_START_LOAD_END => --wait in to end Pending is changing the output
                    ISCMD <= DATAout;
                    if nIORQin = '1' or nRDin = '1'  then -- e227 in ended
                        if ISCMD(6 downto 4)= CASSIN then
                           cass_state <= CASS_IN_PENDING;
                        else
                           cass_state <= CASS_START_LOAD;  --COP do not have a cass in byte yet 
                        end if;
                    end if;  

                when CASS_IN_PENDING =>
                    -- Await ROM acknowledgment write to port 06 e22d out
                    if nIORQin = '0' and nWRin = '0' and ADDRin = x"06" then                         
                        cass_state <= CASS_IN_PENDING_END;
                    end if;

                when CASS_IN_PENDING_END => 
                    newCOPCMD <= DATAIN;
                    if nIORQin = '1' or nWRin = '1'  then
                        cass_state <= CASS_IN_ACK;
                    end if;

                when CASS_IN_ACK =>
                    -- Await ROM access to port 07  e272 out
                    if nIORQin = '0' and  nWRin = '0' and ADDRin = x"07"  then
                        cass_state <= CASS_IN_DATA_GET;                                           
                    end if;

                when CASS_IN_DATA_GET=>
                        nbMemAccess <= '1'; --request memory data                        
                        nbMemRD <= '0'; --request to read
                        --wait for bus ack then get byte
                        if Z80_In.BUS_ACK_N='0' then  
                          cass_state <= CASS_IN_DATA_GET1;
                        end if;    

                when CASS_IN_DATA_GET1=> -- wait
                           cass_state <= CASS_IN_DATA_GET2;                                                   

                when CASS_IN_DATA_GET2=> -- wait ram to stabilize  
                           cassette_data_byte <= Z80_In_raw.Z80_Data_raw; --faster on fpga clock                           
                           cass_state <= CASS_IN_DATA_GET3;                         
                
                when CASS_IN_DATA_GET3=> --to set the byte on cass stream we need a clock to set cassette_data_byte
                           cassette_data_byte <= Z80_In_raw.Z80_Data_raw; --faster on fpga clock 
                           sByteSet <='1';
                           cass_state <= CASS_IN_DATA;                         

                when CASS_IN_DATA =>                           
                           nbMemAccess <= '0'; --NOT request memory data                                                    
                           sByteSet <='0';
                    -- ROM reads port 06 to obtain cassette data byte e255 in
                    if nIORQin = '0' and nRDin = '0' and ADDRin = x"06" then                        
                        cass_addr <= cass_addr + 1; --set next address   
                        cass_state <= CASS_IN_DONE;
                    end if;

                when CASS_IN_DONE =>  
                        if nIORQin = '1' or nRDin = '1' then -- wait for the iorq to finish
                           if sBlockEnd='1' then 
                              onLoading <= '0'; 
                              cass_state <= CASS_IDLE;                             
                           else
                               cass_state <= CASS_START_LOAD;
                           end if;
                        end if;     
                        

                when CASS_OUT_PENDING =>
                    -- Await ROM acknowledgment write to port 06
                    if nIORQin = '0' and nWRin = '0' and ADDRin = x"06" then
                        cass_state <= CASS_OUT_ACK;                      
                    end if;


                when CASS_OUT_ACK =>
                    -- Await ROM access to port 07
                    if nIORQin = '0' and (nRDin = '0' or nWRin = '0') and ADDRin = x"07"   then
                        cass_state <= CASS_OUT_DATA;
                    end if;

                when CASS_OUT_DATA =>
                    -- ROM writes actual cassette data byte to port 06
                    if nIORQin = '0' and nWRin = '0' and ADDRin = x"06" then
                        cassette_data_byte <= DATAin;
                        -- TODO CASSETTE OUTPUT:
                        -- Insert memory/tape-buffer write operation here.
                        -- The byte to store is cassette_data_byte.
                        cass_state <= CASS_IDLE;
                    end if;

                when others =>
                    cass_state <= CASS_IDLE;
            end case;
            
        end if;
    end process;


    KBDOUT <= '0' & KBD & '1' & KB_Stop & "00" WHEN KBStatus = KBD_NOKEY
         ELSE x"85"         WHEN KBStatus = KBD_SIGKEY or KBStatus = KBD_RMKEY
         ELSE key_byte_sig  WHEN KBStatus = KBD_SEND
         ELSE x"00";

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
        ELSE  '0' & CASSOUT  & '0' & KB_Stop & "00" WHEN nIORQin='0' and nRDin='0' AND ADDRin=x"06" AND cass_state = CASS_OUT_PENDING   and NB_patched='0'  -- Cassette Output vector (0x40)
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

    outputData <= '0' WHEN nIORQin='0' and nRDin='0' AND (ADDRin=x"06" OR ADDRin=x"14"  OR ADDRin=x"03" OR ADDRin=x"16" or ADDRin=x"80") -- WE GIVE DATA on ports 6,20,22 ,72(KB),3                   
               ELSE '1';              


--Dataout is not needed if we set PS2_DSn='0' ors the RS232 it is done on toplevel

--COPINTBAR	EQU 7		;COP status bit
--CLKINTBAR	EQU 5		;Frame Clock status bit
--ACINTBAR	EQU 6       ;1 NOT INT
--UPTINTBAR	EQU 4       ;1 NOT INT
--POWTEST	EQU 1       ;0 FOR POWER
--EXTEST	EQU 0       ;1 MEANS 24
    DATAout <= cassette_data_byte WHEN nIORQin='0' and nRDin='0' AND ADDRin=x"06" AND (cass_state = CASS_IN_DATA or cass_state = CASS_IN_DONE) -- Cassette data byte
       ELSE   COPCTL2 WHEN nIORQin='0' and nRDin='0'  AND  ADDRin=x"06"
	   ELSE COPint&'1'&FRMint& "11101" WHEN nIORQin='0' and nRDin='0' AND  ADDRin=x"14" --IN 20 STATUS REGISTER 9/9/2016
       ELSE std_logic_vector(to_unsigned(MAINCLOCK /(2**cpu_speed), DATAout'length)) WHEN  nIORQin='0' and nRDin='0' AND  ADDRin=x"80" -- READ THE CPU CLOCK BY IN 128,A
     --    ELSE std_logic_vector(to_unsigned(cpu_speed, DATAout'length)) WHEN  nIORQin='0' and nRDin='0' AND  ADDRin=x"80" -- READ THE CPU CLOCK BY IN 128,A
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

    io_strobe <= '1' when (Z80_In.Z80_IORQ_N = '0' and (Z80_In.Z80_WR_N = '0' or Z80_In.Z80_RD_N = '0')) 
                 else '0';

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
    Z80_Out.MMU_nSET_RO_N  <= '0' WHEN (Z80_In.Z80_IORQ_N = '0' AND Z80_In.Z80_WR_N = '0' AND Z80_IO_ADDR = x"E3")
                      ELSE '1';
                      
    -- Port 2: Set Read/Write Protection (C_MMU_SET_RW_ADDR = x"02")
    Z80_Out.MMU_nSET_RW_N  <= '0' WHEN (Z80_In.Z80_IORQ_N = '0' AND Z80_In.Z80_WR_N = '0' AND Z80_IO_ADDR = x"E4")
                      ELSE '1';
                      
    -- Z80 Clock Selection Register Write Strobe Generation
    -- This signal is active low when the Z80 reads/writes  to the I/O port (nIORQ=0)
    -- whose address matches the CLK_SEL_PORT_ADDR (x"80").
    Z80_Out.CLK_SEL_RG_N    <= '0' when (Z80_In.Z80_IORQ_N = '0' and Z80_IO_ADDR(7 downto 0) = CLK_SEL_PORT_ADDR)
                   else '1';

    Z80_Out.UART_CS_N       <= '0' when (Z80_In.Z80_IORQ_N = '0' and  Z80_IO_ADDR(7 downto 3) = UART_PORT_BASE(7 downto 3)) 
                  else '1';

--newbrain only read until we change the 8000 rom
    Z80_Out.PS2_DS_N        <= '0' when (Z80_In.Z80_IORQ_N = '0' AND Z80_In.Z80_RD_N = '0' and Z80_IO_ADDR = C_PS2_PORT_ADDR  )
                  else '1';

    Z80_Out.VD_DS_N         <= '0' when (Z80_In.Z80_IORQ_N = '0' and Z80_IO_ADDR = C_VD_PORT_ADDR)
                  else '1';

    Z80_Out.I2C_CS_N        <= '0' when (Z80_In.Z80_IORQ_N = '0' and Z80_IO_ADDR(7 downto 3) =  C_I2C_PORT_ADDR_BASE(7 downto 3))
                  else '1';

    Z80_Out.SYS_CS_N        <= '0' when (Z80_In.Z80_IORQ_N = '0' and Z80_IO_ADDR = C_SYS_PORT_ADDR)
                  else '1';

    -- ***************************************************************
    -- ** 3. WAIT STATE GENERATION **
    -- ***************************************************************
    
    -- Placeholder: For the moment, assert Z80_WAIT_N high (no wait states)
    internal_wait_n <= '1';
    
    Z80_Out.Z80_WAIT_N <= internal_wait_n;


    -- ***************************************************************
    -- ** 4. INTERRUPT MANAGEMENT **
    -- ***************************************************************
    
    -- interrupt 
    Z80_Out.Z80_INT_N <= Z80_In.INT_REQ_N and nINTout;
    
END behavioral;