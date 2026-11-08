#include <neorv32.h>
#include <string.h>
#include "CDT_TapePlayer.h"
#include "bus_periph.h"

static uint32_t dbg_edges = 0, dbg_calls = 0;
uint8_t b0 = 0, b1 = 0, b2 = 0;

volatile bool cdt_play      = false;
volatile bool cdt_reset_req = false;

/* ---------------- RAM access (8-bit SRAM, little endian) ---------------- */
#define CDT_MEM ((volatile uint8_t *)CDT_START_ADDR)

//static inline uint8_t  rd8 (uint32_t o) { return CDT_MEM[o]; }
static inline uint8_t rd8(uint32_t o)
{
  uint8_t a, b;
  do { a = CDT_MEM[o]; b = CDT_MEM[o]; } while (a != b);
  return a;
}
static inline uint16_t rd16(uint32_t o) { return (uint16_t)(rd8(o) | (rd8(o + 1) << 8)); }
static inline uint32_t rd24(uint32_t o) { return rd16(o) | ((uint32_t)rd8(o + 2) << 16); }
static inline uint32_t rd32(uint32_t o) { return rd16(o) | ((uint32_t)rd16(o + 2) << 16); }

/* ---------------- State ---------------- */
typedef enum {
  PH_NEXT_BLOCK, PH_PILOT, PH_SYNC1, PH_SYNC2, PH_DATA,
  PH_PULSES, PH_PAUSE, PH_END, PH_ERROR
} phase_t;

static struct {
  uint32_t pos;                   /* offset of next block ID */
  phase_t  phase;
  uint16_t pilot_len, sync1, sync2, zero_len, one_len;
  uint16_t pilot_cnt;
  uint8_t  used_bits;
  uint8_t  bit_idx, half;
  uint32_t data_pos, data_len, byte_idx;
  uint32_t pause_ms;
  uint32_t pulse_pos;
  uint16_t pulses_left;
  uint32_t loop_pos;
  uint16_t loop_cnt;
  uint32_t block_no;
  uint8_t  block_id;
  uint32_t level_req;
  bool     halt;                  /* stop-the-tape requested by block 0x20 with 0 ms */
} t;

static uint32_t file_len     = 0;
static uint64_t next_edge    = 0;
static uint64_t remaining    = 0;   /* ticks left when motor/play paused */
static bool     running      = false;
static bool     level        = false;
static uint32_t q16_ticks;          /* ticks per T-state, Q16 fixed point */

/* ---------------- Output ---------------- */
static void set_level(bool l)
{
  level = l;
  bool out = CDT_INVERT ? !l : l;
  if (out) neorv32_gpio_pin_set(CDT_OUT_PIN);
  else     neorv32_gpio_pin_clr(CDT_OUT_PIN);
}

static inline uint64_t tstates_to_ticks(uint32_t ts)
{
  return ((uint64_t)ts * q16_ticks) >> 16;
}

/* ---------------- Block parser ---------------- */
static void start_data_block(void)
{
  t.byte_idx = 0; t.bit_idx = 0; t.half = 0;
  if (t.used_bits == 0 || t.used_bits > 8) t.used_bits = 8;
  if (t.zero_len == 0) t.zero_len = 1;
  if (t.one_len  == 0) t.one_len  = 1;
  if (t.pilot_len == 0) t.pilot_cnt = 0;
  t.phase = PH_PILOT;
}

static bool parse_block(void)
{
        if (cdt_check_file_end())
                return false;

        uint32_t p = t.pos;
        uint8_t id = rd8(p++);
        t.block_no++;
        t.block_id = id;

        /* defaults: no pilot, no sync, no pause */
        t.pilot_cnt = 0;
        t.sync1 = 0;
        t.sync2 = 0;
        t.pause_ms = 0;
        t.data_len = 0;
        t.pulses_left = 0;

        // bus_uart0_printf("ID=%u Bl_NO:%u\n", id, cdt_block_number());

        switch (id)
        {

        case 0x10: /* standard speed (ZX timings) */
                t.pause_ms = rd16(p);
                t.data_len = rd16(p + 2);
                t.data_pos = p + 4;
                t.pilot_len = 2168;
                t.sync1 = 667;
                t.sync2 = 735;
                t.zero_len = 855;
                t.one_len = 1710;
                t.used_bits = 8;
                t.pilot_cnt = (rd8(t.data_pos) < 128) ? 8063 : 3223;
                t.pos = t.data_pos + t.data_len;
                start_data_block();
                return true;

        case 0x11: /* turbo speed data (used by CPC) */
                t.pilot_len = rd16(p);
                t.sync1 = rd16(p + 2);
                t.sync2 = rd16(p + 4);
                t.zero_len = rd16(p + 6);
                t.one_len = rd16(p + 8);
                t.pilot_cnt = rd16(p + 10);
                t.used_bits = rd8(p + 12);
                t.pause_ms = rd16(p + 13);
                t.data_len = rd24(p + 15);
                t.data_pos = p + 18;
                t.pos = t.data_pos + t.data_len;
                b0 = rd8(p + 15), b1 = rd8(p + 16), b2 = rd8(p + 17);
                /* store them in globals and print later: expect 07 01 00 */
                start_data_block();
                return true;

        case 0x12: /* pure tone */
                t.pilot_len = rd16(p);
                t.pilot_cnt = rd16(p + 2);
                t.pos = p + 4;
                t.byte_idx = 0;
                t.bit_idx = 0;
                t.half = 0;
                t.used_bits = 8;
                t.zero_len = t.one_len = 1;
                t.phase = PH_PILOT;
                return true;

        case 0x13: /* pulse sequence */
                t.pulses_left = rd8(p);
                t.pulse_pos = p + 1;
                t.pos = p + 1 + 2u * t.pulses_left;
                t.phase = PH_PULSES;
                return true;

        case 0x14: /* pure data */
                t.zero_len = rd16(p);
                t.one_len = rd16(p + 2);
                t.used_bits = rd8(p + 4);
                t.pause_ms = rd16(p + 5);
                t.data_len = rd24(p + 7);
                t.data_pos = p + 10;
                t.pos = t.data_pos + t.data_len;
                start_data_block();
                return true;

        case 0x20: /* pause / stop the tape */
                t.pause_ms = rd16(p);
                t.pos = p + 2;
                if (t.pause_ms == 0)
                {
                        t.halt = true;
                        t.phase = PH_NEXT_BLOCK;
                }
                else
                {
                        t.phase = PH_PAUSE;
                }
                return true;

        case 0x24: /* loop start */
                t.loop_cnt = rd16(p);
                t.loop_pos = p + 2;
                t.pos = p + 2;
                t.phase = PH_NEXT_BLOCK;
                return true;

        case 0x25: /* loop end */
                if (t.loop_cnt > 1)
                {
                        t.loop_cnt--;
                        p = t.loop_pos;
                }
                t.pos = p;
                t.phase = PH_NEXT_BLOCK;
                return true;

        /* ---- blocks that are just skipped ---- */
        case 0x15:
                p += 8 + rd24(p + 5);
                break; /* direct recording: NOT supported, skipped */
        case 0x18:
                p += 4 + rd32(p);
                break; /* CSW recording: skipped      */
        case 0x19:
                p += 4 + rd32(p);
                break; /* generalized data: skipped   */
        case 0x26:
                p += 2 + 2u * rd16(p);
                break; /* call sequence: skipped      */
        case 0x27:
                break; /* return from sequence        */
        case 0x28:
                p += 2 + rd16(p);
                break; /* select block: skipped       */
        case 0x21:
                p += 1 + rd8(p);
                break; /* group start   */
        case 0x22:
                break; /* group end     */
        case 0x23:
                p += 2;
                break; /* jump (ignored)*/
        case 0x2A:
                p += 4;
                break; /* stop if 48k   */
        case 0x2B:  /* 4-byte length (=1), then the level byte */
                t.level_req = rd8(p + 4);   /* apply: set_level(level_req) */
                p += 5; break;
        case 0x30:
                p += 1 + rd8(p);
                break; /* text desc.    */
        case 0x31:
                p += 2 + rd8(p + 1);
                break; /* message       */
        case 0x32:
                p += 2 + rd16(p);
                break; /* archive info  */
        case 0x33:
                p += 1 + 3u * rd8(p);
                break; /* hardware type */
        case 0x35:
                //p += 14 + rd32(p + 10);
                p += 20 + rd32(p + 16);
                break; /* custom info   */
        case 0x5A:
                p += 9;
                break; /* glue block    */

        default:
                t.phase = PH_ERROR;
                return false;
        }

  t.pos = p;
  t.phase = PH_NEXT_BLOCK;
  return true;
}

/* ---------------- Pulse generator ----------------
   Returns length of next pulse in T-states (0 = end of tape / error).
   *force_low = true -> drive line low instead of toggling (pauses). */
static uint32_t next_pulse(bool *force_low)
{
  *force_low = false;

  for (;;) {
    switch (t.phase) {

      case PH_PILOT:
        if (t.pilot_cnt) { t.pilot_cnt--; return t.pilot_len; }
        t.phase = PH_SYNC1;
        break;

      case PH_SYNC1:
        t.phase = PH_SYNC2;
        if (t.sync1) return t.sync1;
        break;

      case PH_SYNC2:
        t.phase = PH_DATA;
        if (t.sync2) return t.sync2;
        break;

      case PH_DATA: {
        if (t.byte_idx >= t.data_len) { t.phase = PH_PAUSE; break; }
        uint8_t bits_here = (t.byte_idx == t.data_len - 1) ? t.used_bits : 8;
        uint8_t cur = rd8(t.data_pos + t.byte_idx);
        uint16_t len = ((cur >> (7 - t.bit_idx)) & 1) ? t.one_len : t.zero_len;
        t.half ^= 1;
        if (t.half == 0) {                       /* both pulses of this bit done */
          if (++t.bit_idx >= bits_here) { t.bit_idx = 0; t.byte_idx++; }
        }
        return len;
      }

      case PH_PULSES:
        if (t.pulses_left) {
          uint16_t v = rd16(t.pulse_pos);
          t.pulse_pos += 2; t.pulses_left--;
          return v ? v : 1;
        }
        t.phase = PH_NEXT_BLOCK;
        break;

      case PH_PAUSE:
        t.phase = PH_NEXT_BLOCK;
        if (t.pause_ms) {
          *force_low = true;
          return t.pause_ms * (CDT_Z80_HZ / 1000UL);   /* ms -> T-states */
        }
        break;

      case PH_NEXT_BLOCK:
        if (t.halt) {                    /* block 0x20 with 0 ms: stop the tape */
          t.halt = false;
          cdt_play = false;
          *force_low = true;
          return 1;
        }
        if (!parse_block()) return 0;
        break;

      case PH_END:
      case PH_ERROR:
      default:
        return 0;
    }
  }
}

/* ---------------- Reset ---------------- */
static void do_reset(void)
{
  memset(&t, 0, sizeof(t));
  running   = false;
  remaining = 0;
  next_edge = 0;
  set_level(false);

  /* validate header: "ZXTape!" 0x1A major minor */
  static const char sig[7] = { 'Z','X','T','a','p','e','!' };
  bool ok = (file_len >= 10) && (rd8(7) == 0x1A);
  for (int i = 0; ok && i < 7; i++) if (rd8(i) != (uint8_t)sig[i]) ok = false;

  if (ok) { t.pos = 10; t.phase = PH_NEXT_BLOCK; }
  else    { t.phase = PH_ERROR; }
}

/* ---------------- Public API ---------------- */


/* Read the 4-byte little-endian TOTBYTES from the OS variable page */
static uint32_t read_totbytes(void)
{
  volatile uint8_t *p = (volatile uint8_t *)TOTBYTES_ADDR;
  return  (uint32_t)p[0]
       | ((uint32_t)p[1] << 8)
       | ((uint32_t)p[2] << 16)
       | ((uint32_t)p[3] << 24);
}

static void dump_mem(uint32_t addr, uint32_t n)
{
  volatile uint8_t *p = (volatile uint8_t *)addr;
  for (uint32_t i = 0; i < n; i++) {
    if ((i & 15) == 0) bus_uart0_printf("\n%x: ", (unsigned int)(addr + i));
    bus_uart0_printf("%x ", (unsigned int)p[i]);
  }
  bus_uart0_printf("\n");
}

/* Call when the user selects a new file (after the Z80 side finished loading it) */
void cdt_reload(void)
{
  cdt_play = false;                 /* stop feeding while rewinding */
        
    //  dump_mem(PAGE_ADDR(VARS_PAGE) + 0x2D3, 4); 
    //  dump_mem(CDT_START_ADDR, 64);            /* should start: 5A 58 54 61 70 65 21 1A */

  uint32_t tb = read_totbytes();
  if (tb < 10 || tb > CDT_MAX_LEN) {
     bus_uart0_printf("Bad TOTBYTES %x\n", (unsigned int)tb);
     return;                      /* leave cdt_play false */
  }

  cdt_set_length(tb);  /* clamps to CDT_MAX_LEN        */

  //bus_uart0_printf("File LEN: %u\n", (uint32_t)tb);

  do_reset();                       /* pos = start, clears all vars, validates header */

  cdt_play = true;                /* motor bit 4 still gates the pulses */
}

void cdt_init(void)
{
  q16_ticks = (uint32_t)(((uint64_t)CDT_CPU_CLK_HZ << 16) / CDT_Z80_HZ);
  cdt_play  = false;
  cdt_reload();
}

bool cdt_check_file_end(void)
{
  bool block_done =
      (t.phase == PH_NEXT_BLOCK) ||
      (t.phase == PH_PAUSE)      ||
      (t.phase == PH_END)        ||
      (t.phase == PH_DATA && t.byte_idx >= t.data_len);

  if (t.pos >= file_len && block_done) {
    t.phase = PH_END;
    return true;
  }
  return false;
}

void cdt_set_length(uint32_t len)
{
  file_len = (len > CDT_MAX_LEN) ? CDT_MAX_LEN : len;
}

void cdt_update(void)
{

   dbg_calls++;                              /* FIRST line, before any return */

  if (cdt_reset_req) {
    cdt_reset_req = false;
    do_reset();
  }

  bool motor = (neorv32_gpio_port_get() >> CDT_MOTOR_BIT) & 1u;
  bool run   = cdt_play && motor && (t.phase != PH_END) && (t.phase != PH_ERROR);
  uint64_t now = CDT_TIME_NOW();

  if (!run) {
    if (running) {                          /* just stopped: remember time left */
      int64_t r = (int64_t)(next_edge - now);
      remaining = (r > 0) ? (uint64_t)r : 0;
      running = false;
    }
    return;
  }

  if (!running) {                           /* just (re)started */
    next_edge = now + remaining;
    remaining = 0;
    running   = true;
  }

  if ((int64_t)(now - next_edge) < 0) return;   /* not yet time for next edge */

  bool force_low;
  uint32_t ts = next_pulse(&force_low);
  if (ts == 0) {                            /* end of tape */
    set_level(false);
    if (t.phase != PH_ERROR) t.phase = PH_END;
    return;
  }

  set_level(force_low ? false : !level);
  dbg_edges++;    
  next_edge += tstates_to_ticks(ts);        /* accumulate -> no drift */
}

bool     cdt_is_finished(void)   { return t.phase == PH_END;   }
bool     cdt_has_error(void)     { return t.phase == PH_ERROR; }
uint32_t cdt_block_number(void)  { return t.block_no;          }
uint8_t  cdt_block_id(void)      { return t.block_id;          }
uint32_t cdt_tape_pos(void)      { return t.pos;               }


/* in cdt_update(): dbg_calls++ at the top, dbg_edges++ after each set_level() */
uint32_t cdt_dbg_edges(void) { return dbg_edges; }
uint32_t cdt_dbg_calls(void) { return dbg_calls; }

void cdt_dbg_state(uint32_t *v)
{
  v[0] = t.phase;
  v[1] = t.pilot_cnt;
  v[2] = t.byte_idx;
  v[3] = t.data_len;
  v[4] = t.pos;
  v[5] = t.pause_ms;
}