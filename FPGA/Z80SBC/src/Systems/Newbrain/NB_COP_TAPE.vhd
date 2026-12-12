LIBRARY ieee;
USE ieee.std_logic_1164.all;
USE IEEE.NUMERIC_STD.ALL;
use ieee.std_logic_unsigned.all;
USE work.defs_pkg.ALL;

ENTITY NB_COP_TAPE IS
    PORT (
        CLK_FPGA            : IN  std_logic;
        nRESET              : IN  std_logic;
        -- Z80 bus (decoded by top level)
        ADDRin              : IN  std_logic_vector(7 downto 0);
        DATAout             : IN  std_logic_vector(7 downto 0);   -- byte the system drives to the CPU
        COPCMD              : IN  std_logic_vector(7 downto 0);   -- current COP command (from NB_COP)
        Z80_In              : IN  t_z80_to_system;
        Z80_In_raw          : IN  t_z80_to_sys_raw;
        OTSigs_in           : IN  t_ot_sigs_to_system;
        -- memory access request (to OTSigs_out at top level)
        nbMemAccess         : OUT std_logic := '0';
        nbMemRD             : OUT std_logic := '0';
        cass_addr           : OUT std_logic_vector(19 downto 0);
        cass_page_offset    : OUT unsigned(19 downto 0);
        -- cassette data / status
        cassette_data_byte  : OUT std_logic_vector(7 downto 0) := (others => '0');
        onLoading           : OUT std_logic := '0';
        sBlockEnd           : OUT std_logic := '0';
        sEjectTape          : OUT std_logic := '0';
        IS_CassErr          : OUT std_logic := '0';
        -- decoded cass_state flags (so the state enum stays private to this module)
        cass_rd_data_flag        : OUT std_logic;   -- cass_state = CASS_IN_DATA or CASS_IN_DONE
        cass_out_pend_flag    : OUT std_logic    -- cass_state = CASS_OUT_PENDING
    );
END NB_COP_TAPE;

ARCHITECTURE behavioral OF NB_COP_TAPE IS


signal DATAin       :std_logic_vector(8-1 downto 0);
signal nIORQin      : STD_LOGIC; 
signal nWRin        : std_logic;
signal nRDin        : std_logic;
--WHEN BITS 4-6 IS 000=REGINT, 001=CASSERR, 010=CASSIN, 011=KBD, 100=CASSOUT 
constant CASSIN  : std_logic_vector(2 downto 0) := "010";

--memory access
-- Cassette state machine & signals
type t_cass_state is (CASS_IDLE, CASS_START_LOAD, CASS_START_LOAD_END, CASS_IN_PENDING, CASS_IN_PENDING_END, CASS_IN_ACK, CASS_IN_DATA_GET, CASS_IN_DATA_GET1, CASS_IN_DATA_GET2, CASS_IN_DATA_GET3, CASS_IN_DATA, CASS_IN_DONE, CASS_OUT_PENDING, CASS_OUT_ACK, CASS_OUT_DATA);
signal cass_state : t_cass_state := CASS_IDLE;
signal cassette_active_vector : std_logic_vector(7 downto 0) := x"00";
signal cass_byte : std_logic_vector(7 downto 0) := (others => '0');
constant cass_Start_Page: std_logic_vector(7 downto 0) := x"1A"; --starting page in ram File is saved
signal prvTapeLoaded : std_logic := '0';
signal sByteSet  : std_logic := '0';
signal sTapeEnd : std_logic := '0';
signal sStreamReset : std_logic := '0';
signal newCOPCMD :  std_logic_vector(8-1 downto 0);  --cop command to the cop via out 6
signal ISCMD :  std_logic_vector(8-1 downto 0); --interrupt service command from cop via in 6
signal start_pend  : std_logic := '0';
signal isMotorOn  : std_logic := '0';
constant START_DELAY_CLKS : std_logic_vector(16-1 downto 0) := x"C350"; --50000
signal start_delay : std_logic_vector(16-1 downto 0);

BEGIN

    Datain  <= Z80_In.Z80_Data;
    nIORQin <= Z80_In.Z80_IORQ_N;
    nWRin   <= Z80_In.Z80_WR_N;
    nRDin   <= Z80_In.Z80_RD_N;

    cass_rd_data_flag     <= '1' when (cass_state = CASS_IN_DATA or cass_state = CASS_IN_DONE) else '0';
    cass_out_pend_flag <= '1' when (cass_state = CASS_OUT_PENDING) else '0';
    cass_page_offset <= resize(unsigned(cass_Start_Page), 20) sll 13;-- starting address in RAM for cassette data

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

END behavioral;