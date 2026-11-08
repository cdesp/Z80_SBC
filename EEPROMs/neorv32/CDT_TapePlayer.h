#ifndef CDT_PLAYER_H
#define CDT_PLAYER_H

#include <stdint.h>
#include <stdbool.h>

extern uint8_t b0, b1, b2;

/* ---------------- Memory layout ---------------- */
#define SRAM_BASE_ADDR_U32  0x40000000UL
#define SRAM_SIZE           0x00100000UL            /* 1 MB */
#define PAGE_SIZE_BYTES     8192UL
#define PAGE_ADDR(p)        (SRAM_BASE_ADDR_U32 + ((uint32_t)(p) * PAGE_SIZE_BYTES))

#define CDT_PAGE            0x1AUL                  /* <-- CDT file page */
#define CDT_START_ADDR      PAGE_ADDR(CDT_PAGE)

/* OS variables page */
#define VARS_PAGE           0x7FUL
#define BLSTACKP_OFFSET     0x201UL                  /* address of @BLSTACKP (1 byte) */
#define OSVARS_BASE         (BLSTACKP_OFFSET + 1UL) /* @OSVARS = 202 */
#define TOTBYTES_OFFSET_IN_OSVARS  209UL            /* sum of all DEFS before @TOTBYTES */
#define TOTBYTES_ADDR       (PAGE_ADDR(VARS_PAGE) + OSVARS_BASE + TOTBYTES_OFFSET_IN_OSVARS)

/* File can't extend into the variables page */
#define CDT_MAX_LEN         (PAGE_ADDR(VARS_PAGE) - CDT_START_ADDR)

/* ---------------- Hardware config ---------------- */
#define CDT_CPU_CLK_HZ      50000000UL   /* your NEORV32 clock (must match mtime tick) */
//#define CDT_Z80_HZ          4000000UL     /* CDT timings are in 4 MHz T-states */
#define CDT_Z80_HZ          3500000UL     /* CDT timings are in 4 MHz T-states */
#define CDT_OUT_PIN         0             /* gpio_outputs bit -> CPC cassette read line */
#define CDT_MOTOR_BIT       4             /* gpio_inputs bit  <- PPI port C bit 4 */
#define CDT_INVERT          0             /* set to 1 if your hardware inverts the line */

/* 64-bit free-running cycle counter, safe against low-word rollover */
static inline uint64_t cdt_cycle_get(void)
{
  uint32_t hi, lo, hi2;
  do {
    __asm__ volatile ("csrr %0, cycleh" : "=r"(hi));
    __asm__ volatile ("csrr %0, cycle"  : "=r"(lo));
    __asm__ volatile ("csrr %0, cycleh" : "=r"(hi2));
  } while (hi != hi2);
  return ((uint64_t)hi << 32) | lo;
}

#define CDT_TIME_NOW()      cdt_cycle_get()

/* Time source: 64-bit free-running counter ticking at CPU clock.
   v1.9+: neorv32_clint_time_get()   older: neorv32_mtime_get_time() */
#ifndef CDT_TIME_NOW
#define CDT_TIME_NOW()      neorv32_clint_time_get()
#endif

/* ---------------- Control (set these from your app) ---------------- */
extern volatile bool cdt_play;        /* true = feed pulses, false = pause feeding   */
extern volatile bool cdt_reset_req;   /* set true = rewind to start and clear state  */

/* ---------------- API ---------------- */
void     cdt_init(void);                  /* call once at boot                        */
void     cdt_set_length(uint32_t len);    /* size in bytes of the file now in RAM     */
void     cdt_update(void);                /* call as often as possible (main loop)    */
bool cdt_check_file_end(void);
bool     cdt_is_finished(void);
bool     cdt_has_error(void);
uint32_t cdt_block_number(void);
uint8_t cdt_block_id(void);
uint32_t cdt_tape_pos(void);
void cdt_reload(void);   /* read TOTBYTES from RAM, rewind, clear state */
uint32_t cdt_dbg_edges(void);
uint32_t cdt_dbg_calls(void);
void cdt_dbg_state(uint32_t *v);

#endif