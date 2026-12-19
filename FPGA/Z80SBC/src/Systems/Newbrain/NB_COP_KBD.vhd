LIBRARY ieee;
USE ieee.std_logic_1164.all;
USE IEEE.NUMERIC_STD.ALL;
use ieee.std_logic_unsigned.all;
USE work.defs_pkg.ALL;

ENTITY NB_COP_KBD IS
    PORT (
        CLK_FPGA            : IN  std_logic;
        MYCPUCLK            : IN  std_logic;                      -- Z80 CPU clock
        nRESET              : IN  std_logic;
        SystemActive        : IN  std_logic;
        NB_PATCHED          : IN  std_logic;
        nIORQin             : IN  std_logic;
        nRDin               : IN  std_logic;
        ADDRin              : IN  std_logic_vector(7 downto 0);
        OTSigs_in           : IN  t_ot_sigs_to_system;
        ps2_rd_req_sig      : OUT std_logic;                      -- ask for next PS/2 byte (to OTSigs_out)
        KB_Stop             : OUT std_logic;                      -- STOP key pressed
        KBintReal           : OUT std_logic := '0';               -- regular NB keyboard interrupt
        KBDOUT              : OUT std_logic_vector(7 downto 0)    -- keyboard vector for IN 6
    );
END NB_COP_KBD;

ARCHITECTURE behavioral OF NB_COP_KBD IS

--WHEN BITS 4-6 IS 000=REGINT, 001=CASSERR, 010=CASSIN, 011=KBD, 100=CASSOUT 
constant KBD     : std_logic_vector(2 downto 0) := "011";

-- Keyboard & Cassette internal signals
signal ps2_data_byte  : std_logic_vector(7 downto 0);
signal key_byte_sig   : std_logic_vector(7 downto 0);
signal key_avail_sig  : std_logic;
signal key_taken_sig  : std_logic;
type t_kbd_state is (KBD_NOKEY, KBD_SIGKEY, KBD_RMKEY, KBD_SEND);
signal KBStatus       : t_kbd_state := KBD_NOKEY;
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

BEGIN

    KBDOUT <= '0' & KBD & '1' & KB_Stop & "00" WHEN KBStatus = KBD_NOKEY
         ELSE x"85"         WHEN KBStatus = KBD_SIGKEY or KBStatus = KBD_RMKEY
         ELSE key_byte_sig  WHEN KBStatus = KBD_SEND
         ELSE x"00";

    --------------------------------------------------------------------------------
    -- NewBrain PS/2 Keyboard Translator 
    --------------------------------------------------------------------------------
     process(CLK_FPGA, nRESET, NB_PATCHED, SystemActive)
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
        -- SystemActive remains low while the tool NMI owns the keyboard
        -- stream, including the interval after SYS_SEL is restored to
        -- Newbrain and before the MMU restore is complete.
        if nRESET = '0' or NB_PATCHED = '1' or SystemActive = '0' then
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

            if NB_PATCHED = '1' or SystemActive = '0' then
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

END behavioral;