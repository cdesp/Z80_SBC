#include "neorv32.h"
#include <stdint.h>
#include "bus_periph.h"
#include "CDT_TapePlayer.h"

// Region C: external 8-bit SRAM = 0x40000000 - 0x400FFFFF (1 MB)
#define SRAM_BASE_ADDR   ((volatile uint8_t *) 0x40000000UL)

static const uint8_t BOOTLOADER = 0;
static const uint8_t ATLAS = 1;
static const uint8_t NEWBRAIN = 2;
static const uint8_t SPECTRUM = 3;
static const uint8_t AMSTRAD = 4;

static const char *const sys_names[] = {
    "Bootloader",    // 0
    "CDesp Atlas",   // 1
    "Grundy Newbrain",   // 2
    "Sinclair ZX Spectrum",    // 3
    "Amstrad CPC464"
};

#define SYS_NAMES_COUNT (sizeof(sys_names) / sizeof(sys_names[0]))

const char *get_sys_string(uint8_t sys_sel) {
    if (sys_sel < SYS_NAMES_COUNT) {
        return sys_names[sys_sel];
    }
    return "unknown";
}

//MAX 4 CHARS WITH SPACE 5
static const char *const nb_sub_names[] = {
    " CDsp",   // 0
    " (R) ",   // 1
    " wDsk",   // 2
    " wExp",   // 3
    " CDsp"    // 4
};

#define NB_SUBSYS_NAMES_COUNT (sizeof(nb_sub_names) / sizeof(nb_sub_names[0]))

const char *get_nbSubsys_string(uint8_t sys_sel) {
    if (sys_sel < SYS_NAMES_COUNT) {
        return nb_sub_names[sys_sel];
    }
    return "unk";
}


void doAmstrad(uint8_t cdt){
  static uint8_t load_prev = 0;     /* previous state of bit 0 */
  static uint8_t cdt_prev = 0;
  static uint8_t blk_prev = 0xFF;
  static uint8_t blk = 0xFF;
  uint8_t load    = cdt & 1u;
  uint8_t tp_motor = (cdt >> 4) & 1u; //bit 4 tape motor on off



   if (cdt!=cdt_prev) {
      cdt_prev = cdt;
      //bus_uart0_printf("CDT=%u\n", cdt);
    }

      if (!tp_motor) {  //when tape stops check for file end
       // uint32_t s[6]; cdt_dbg_state(s);
        //bus_uart0_printf("ph=%u idx=%u len=%u pos=%u\n",
          //  (unsigned)s[0], (unsigned)s[2], (unsigned)s[3], (unsigned)s[4]);        
        if (cdt_check_file_end()) {
          bus_uart0_printf("TAPE ENDED!!!\n");
        }
      }
    
    uint64_t now = CDT_TIME_NOW();

    if (!load && load_prev) {          /* falling edge: tape ejected */
      cdt_play = false;
      bus_uart0_printf("NO Tape\n");
    }
    if (load && !load_prev) {          /* rising edge: a tape was just loaded */
      cdt_play = false;      
      cdt_reload();                   /* read TOTBYTES, rewind, clear vars */
      bus_uart0_printf("[%lu] err=%d block=%u Tape Pos=%d \n", now, cdt_has_error(), cdt_block_number(), cdt_tape_pos());
      bus_uart0_printf("Tape Loaded\n");      
    }
    load_prev = load;
    
    // if (cdt_has_error() && cdt_play) {
    //         bus_uart0_printf("[%lu] err=%d block=%u Tape Pos=%d \n", now, cdt_has_error(), cdt_block_number(), cdt_tape_pos());
    //   cdt_reload();
    //   cdt_play = false;
    // }

    blk = cdt_block_number();
    if (blk != blk_prev)
    {
      blk_prev = blk;      
     // bus_uart0_printf("BL=%u BID=%d TP=%d \n", cdt_block_number(), cdt_block_id(), cdt_tape_pos());
    }

     if (cdt_is_finished()) {
       bus_uart0_printf("[%lu] block=%u Tape Pos=%d \n", now, cdt_block_number(), cdt_tape_pos());
       bus_uart0_printf("Tape Ended\n");  
       cdt_reload();
     }

    cdt_update();
}

int main(void) {
  // 1. UART0 for debug output
  //neorv32_cpu_delay_ms(1500);
  bus_uart_init(115200);
  bus_uart0_printf("\n===========================================\n");
  bus_uart0_printf("  NEORV32 Internal CPU - Ver. 0.4 22/11/2026\n");
  bus_uart0_printf("===========================================\n");

  // 2. LCD over the shared I2C
  bus_uart0_printf("[I2C] Initializing LCD...\n");
  lcd_init(20, 4);                 // use lcd_init(16, 2) for a 16x2 display
 
  lcd_set_cursor(0, 2);
  lcd_print_str("Z80 Computer Emu/tor");

  cdt_init(); //CDT Tape Initialization

  uint8_t last_sel = 0xFF;   // invalid value, forces the first print

 
  while (1) {

    uint32_t gpio_in = neorv32_gpio_port_get();
    uint8_t cdt = gpio_in & 0xFF; //bit 0 is tapeloaded, bit 4 is tape motor 1
    uint8_t sys_sel = (gpio_in >> 8) & 0x0F;
    uint8_t sys_sub = (gpio_in >> 12);   
 
    if (sys_sel==AMSTRAD) {
      doAmstrad(cdt);
    }

    if (sys_sel != last_sel) {          // only print on change
      neorv32_cpu_delay_ms(500);
      lcd_init(20, 4);
     // bus_uart0_printf("[GPIO] System Selected: 0x%x\n", (unsigned int)sys_sel);
     // bus_uart0_printf("System: %s\n", get_sys_string(sys_sel));
      lcd_set_cursor(0, 2);
      lcd_print_str("Z80 Computer Emu/tor");      
      lcd_set_cursor(0, 3);
      lcd_print_str(get_sys_string(sys_sel));
      if (sys_sel==NEWBRAIN) {
        lcd_print_str(get_nbSubsys_string(sys_sub));
      }
      last_sel = sys_sel;
    }


  }

  return 0;
}




