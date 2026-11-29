library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity cassette_stream_parser is
    port (
        clk        : in  std_logic;
        rst        : in  std_logic;
        byteset    : in  std_logic;                     -- '1' οταν υπαρχει νεο byte στο cassbyte
        cassbyte   : in  std_logic_vector(7 downto 0);  -- εισερχομενο byte
        at_trailer : out std_logic;                      -- '1' οταν φτασει στο 6 + Length (πριν τα 9 μηδενικα)
        Last_Block : out std_logic;                      -- '1' οταν to τελευταιο block
    );
end entity cassette_stream_parser;

architecture rtl of cassette_stream_parser is

    type state_type is (
        S_SYNC,
        S_LEN_LO,
        S_LEN_HI,
        S_DATA,
        S_BLOCK_TYPE,
        S_CHK_1,
        S_CHK_2,
        S_TRAILER
    );

    signal state         : state_type := S_SYNC;
    signal len_lo_reg    : std_logic_vector(7 downto 0) := (others => '0');
    signal block_len     : integer range 0 to 65535 := 0;
    signal data_cnt      : integer range 0 to 65535 := 0;
    signal trailer_cnt   : integer range 0 to 9 := 0;
    signal trailer_flag  : std_logic := '0';
    signal sLastBlock    : std_logic := '0';

begin

    at_trailer <= trailer_flag;
    Last_Block <= sLastBlock;   

    process(clk, rst)
        variable v_len : integer;
    begin
        if rst = '1' then
            state        <= S_SYNC;
            len_lo_reg   <= (others => '0');
            block_len    <= 0;
            data_cnt     <= 0;
            trailer_cnt  <= 0;
            trailer_flag <= '0';
            sLastBlock   <= '0';

        elsif rising_edge(clk) then
            if byteset = '1' then
                case state is

                    -- Θεση 0: Sync byte ($00)
                    when S_SYNC =>
                        trailer_flag <= '0';
                        if cassbyte = x"00" then
                            state <= S_LEN_LO;
                        end if;

                    -- Θεση 1: Block Length Lo
                    when S_LEN_LO =>
                        len_lo_reg <= cassbyte;
                        state      <= S_LEN_HI;

                    -- Θεση 2: Block Length Hi (Little Endian: Lo, Hi)
                    when S_LEN_HI =>
                        v_len     := to_integer(unsigned(cassbyte & len_lo_reg));
                        block_len <= v_len;
                        data_cnt  <= 0;

                        if v_len > 0 then
                            state <= S_DATA;
                        else
                            -- Αν Length = 0, το Block Type βρισκεται στη θεση 3 + 0 = 3
                            state <= S_BLOCK_TYPE;
                        end if;

                    -- Θεσεις 3 .. 2 + Length: Data
                    when S_DATA =>
                        if data_cnt + 1 < block_len then
                            data_cnt <= data_cnt + 1;
                        else
                            -- Τελειωσαν τα Length bytes -> επομενο byte ειναι στη θεση 3 + Length
                            state <= S_BLOCK_TYPE;
                        end if;

                    -- Θεση 3 + Length: Block Type
                    when S_BLOCK_TYPE =>
                        sLastblock <= cassbyte(6); -- bit 6 set = last block
                        state <= S_CHK_1;

                    -- Θεση 4 + Length: Checksum byte 1
                    when S_CHK_1 =>
                        state <= S_CHK_2;

                    -- Θεση 5 + Length: Checksum byte 2
                    -- Μετα το byte αυτο φτανουμε στη θεση 6 + Length (πριν τα 9 μηδενικα)
                    when S_CHK_2 =>
                       -- trailer_cnt  <= 0;
                        trailer_flag <= '1';
                        state        <= S_TRAILER;

                    -- Θεσεις 6 + Length .. 14 + Length: 9 μηδενικα ($00)
                    when S_TRAILER =>
                        trailer_flag <= '1'; 
                      --  state        <= S_SYNC; --will be reset on next block 
                end case;
            end if;
        end if;
    end process;

end architecture rtl;