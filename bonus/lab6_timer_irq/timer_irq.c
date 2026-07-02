#include <stdint.h>

#define MTIMECMP_ADDR 0x38004000UL
#define MTIME_ADDR    0x3800bff8UL

#define UART_BASE 0x40600000UL
#define UART_TX   (UART_BASE + 0x4)
#define UART_STAT (UART_BASE + 0x8)

static inline void csr_write_mtvec(uint64_t x) {
  asm volatile("csrw mtvec, %0" :: "r"(x));
}

static inline void csr_set_mie(uint64_t x) {
  asm volatile("csrs mie, %0" :: "r"(x));
}

static inline void csr_set_mstatus(uint64_t x) {
  asm volatile("csrs mstatus, %0" :: "r"(x));
}

static inline uint64_t mmio_read64(uint64_t addr) {
  return *(volatile uint64_t *)addr;
}

static inline void mmio_write64(uint64_t addr, uint64_t value) {
  *(volatile uint64_t *)addr = value;
}

static inline uint8_t mmio_read8(uint64_t addr) {
  return *(volatile uint8_t *)addr;
}

static inline void mmio_write8(uint64_t addr, uint8_t value) {
  *(volatile uint8_t *)addr = value;
}

static void uart_putc(char c) {
  if (c == '\n') {
    uart_putc('\r');
  }
  while (mmio_read8(UART_STAT) & 0x8) {
  }
  mmio_write8(UART_TX, (uint8_t)c);
}

static void uart_puts(const char *s) {
  while (*s) {
    uart_putc(*s++);
  }
}

static void set_timer(uint64_t delta) {
  uint64_t now = mmio_read64(MTIME_ADDR);
  mmio_write64(MTIMECMP_ADDR, now + delta);
}

void m_trap_handler(uint64_t mcause, uint64_t mepc) {
  (void)mepc;
  if ((mcause >> 63) && ((mcause & 0xff) == 7)) {
    uart_puts("timer irq\n");
    set_timer(100000);
  }
}

extern void trap_entry(void);

int main(void) {
  csr_write_mtvec((uint64_t)trap_entry);
  set_timer(100000);
  csr_set_mie(1ULL << 7);     // MTIE
  csr_set_mstatus(1ULL << 3); // MIE
  while (1) {
  }
  return 0;
}
