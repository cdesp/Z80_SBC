#ifndef NEORV32_H
#define NEORV32_H

#include <stdint.h>
#include <stddef.h>
#include <stdarg.h>

#define NEORV32_UART0_BASE 0xFFF50000UL
#define NEORV32_GPIO_BASE  0xFFFC0000UL

#define UART0_CTRL (*(volatile uint32_t *)(NEORV32_UART0_BASE + 0x00))
#define UART0_DATA (*(volatile uint32_t *)(NEORV32_UART0_BASE + 0x04))

#define UART_CTRL_EN        0
#define UART_CTRL_BAUD_LSB  6    // bits 15:6 (prescaler in 5:3)
#define UART_CTRL_TX_NFULL  19   // 1 = TX FIFO has space
#define UART_CTRL_TX_BUSY   31   // 1 = shifting out

// GPIO Registers
#define NEORV32_GPIO_INPUT  (*(volatile uint32_t *)(NEORV32_GPIO_BASE + 0x00))
#define NEORV32_GPIO_OUTPUT (*(volatile uint32_t *)(NEORV32_GPIO_BASE + 0x04))


// CPU Delay (~50 MHz clock)
static inline void neorv32_cpu_delay_ms(uint32_t ms) {
  volatile uint32_t count = ms * 5000;
  while (count--) {
    asm volatile("nop");
  }
}

// GPIO Drivers
static inline void neorv32_gpio_port_set(uint32_t val) {
  NEORV32_GPIO_OUTPUT = val;
}

static inline void neorv32_gpio_pin_set(int pin) {
  NEORV32_GPIO_OUTPUT |= (1U << pin);
}

static inline void neorv32_gpio_pin_clr(int pin) {
  NEORV32_GPIO_OUTPUT &= ~(1U << pin);
}

static inline uint32_t neorv32_gpio_port_get(void) {
  return NEORV32_GPIO_INPUT;
}

static inline uint32_t neorv32_gpio_pin_get(int pin) {
  return (NEORV32_GPIO_INPUT >> pin) & 1U;
}

// UART0 Drivers
static inline void neorv32_uart0_setup(uint32_t baud, uint32_t flags) {
  (void)flags;
  uint32_t div = (50000000UL / (2 * baud)) - 1;       // 216 for 115200
  UART0_CTRL = (1U << UART_CTRL_EN) | (div << UART_CTRL_BAUD_LSB);
}
static inline int neorv32_uart0_tx_busy(void) {
  return (UART0_CTRL >> UART_CTRL_TX_BUSY) & 1;
}
static inline void neorv32_uart0_putc(char c) {
  while (!((UART0_CTRL >> UART_CTRL_TX_NFULL) & 1));
  UART0_DATA = (uint32_t)(uint8_t)c;
}
static inline void neorv32_uart0_puts(const char *s) {
  while (*s) { if (*s == '\n') neorv32_uart0_putc('\r'); neorv32_uart0_putc(*s++); }
}

static inline void neorv32_uart0_print(const char *s) {
  while (*s) {
    if (*s == '\n') neorv32_uart0_putc('\r');
    neorv32_uart0_putc(*s++);
  }
}

static inline void neorv32_uart0_print_uint(uint32_t v, uint32_t base, int upper) {
  char buf[11];
  int i = 0;
  const char *digits = upper ? "0123456789ABCDEF" : "0123456789abcdef";
  if (v == 0) buf[i++] = '0';
  while (v) { buf[i++] = digits[v % base]; v /= base; }
  while (i) neorv32_uart0_putc(buf[--i]);
}

static void neorv32_uart0_print_uint64(uint64_t n, uint8_t base) {
  char buf[32];
  int i = 0;
  if (n == 0) {
    neorv32_uart0_putc('0');
    return;
  }
  while (n > 0) {
    uint32_t rem = (uint32_t)(n % base);
    buf[i++] = (rem < 10) ? ('0' + rem) : ('a' + rem - 10);
    n /= base;
  }
  while (i > 0) {
    neorv32_uart0_putc(buf[--i]);
  }
}

static inline void neorv32_uart0_printf(const char *fmt, ...) {
  va_list ap;
  va_start(ap, fmt);
  while (*fmt) {
    char c = *fmt++;
    if (c != '%') {
      if (c == '\n') neorv32_uart0_putc('\r');
      neorv32_uart0_putc(c);
      continue;
    }
    c = *fmt++;
    switch (c) {
      case 's': {
        const char *s = va_arg(ap, const char *);
        neorv32_uart0_print(s ? s : "(null)");
        break;
      }
      case 'c': neorv32_uart0_putc((char)va_arg(ap, int)); break;
      case 'u': neorv32_uart0_print_uint(va_arg(ap, uint32_t), 10, 0); break;
      case 'd': {
        int32_t v = va_arg(ap, int32_t);
        if (v < 0) { neorv32_uart0_putc('-'); neorv32_uart0_print_uint((uint32_t)(-v), 10, 0); }
        else       { neorv32_uart0_print_uint((uint32_t)v, 10, 0); }
        break;
      }
      case 'x': neorv32_uart0_print_uint(va_arg(ap, uint32_t), 16, 0); break;
      case 'X': neorv32_uart0_print_uint(va_arg(ap, uint32_t), 16, 1); break;
      /* --- Added 'l' modifier for 64-bit values --- */
      case 'l': {
        char next_c = *fmt++;
        if (next_c == 'u') {
          neorv32_uart0_print_uint64(va_arg(ap, uint64_t), 10);
        } else if (next_c == 'x') {
          neorv32_uart0_print_uint64(va_arg(ap, uint64_t), 16);
        } else {
          neorv32_uart0_putc('%');
          neorv32_uart0_putc('l');
          if (next_c) neorv32_uart0_putc(next_c);
        }
        break;
      }
      /* ------------------------------------------- */      
      case '%': neorv32_uart0_putc('%'); break;
      case 0:   fmt--; break;            /* format string ended after '%' */
      default:  neorv32_uart0_putc('%'); neorv32_uart0_putc(c); break;
    }
  }
  va_end(ap);
}




#endif // NEORV32_H