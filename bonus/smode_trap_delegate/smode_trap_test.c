#include <stdint.h>

#define UART_BASE 0x40600000UL
#define UART_TX   (UART_BASE + 0x4)
#define UART_STAT (UART_BASE + 0x8)

#define MSTATUS_MPP_MASK (3ULL << 11)
#define MSTATUS_MPP_S    (1ULL << 11)
#define SSTATUS_SIE      (1ULL << 1)
#define SSTATUS_SPIE     (1ULL << 5)
#define SSTATUS_SPP      (1ULL << 8)

extern void s_trap_entry(void);
extern void m_trap_entry(void);
extern char unexpected_m_trap_msg[];

static volatile int trap_seen;

static inline uint64_t csr_read_mstatus(void) { uint64_t x; asm volatile("csrr %0, mstatus" : "=r"(x)); return x; }
static inline void csr_write_mstatus(uint64_t x) { asm volatile("csrw mstatus, %0" :: "r"(x)); }
static inline uint64_t csr_read_sstatus(void) { uint64_t x; asm volatile("csrr %0, sstatus" : "=r"(x)); return x; }
static inline void csr_write_mepc(uint64_t x) { asm volatile("csrw mepc, %0" :: "r"(x)); }
static inline void csr_write_mtvec(uint64_t x) { asm volatile("csrw mtvec, %0" :: "r"(x)); }
static inline void csr_write_stvec(uint64_t x) { asm volatile("csrw stvec, %0" :: "r"(x)); }
static inline void csr_write_medeleg(uint64_t x) { asm volatile("csrw medeleg, %0" :: "r"(x)); }
static inline void csr_write_sepc(uint64_t x) { asm volatile("csrw sepc, %0" :: "r"(x)); }
static inline void csr_set_sstatus(uint64_t x) { asm volatile("csrs sstatus, %0" :: "r"(x)); }

static inline uint8_t mmio_read8(uint64_t addr) {
  return *(volatile uint8_t *)addr;
}

static inline void mmio_write8(uint64_t addr, uint8_t value) {
  *(volatile uint8_t *)addr = value;
}

void uart_putc(char c) {
  if (c == '\n') {
    uart_putc('\r');
  }
  while (mmio_read8(UART_STAT) & 0x8) {
  }
  mmio_write8(UART_TX, (uint8_t)c);
}

void uart_puts(const char *s) {
  while (*s) {
    uart_putc(*s++);
  }
}

static void fail(const char *msg) {
  uart_puts(msg);
  while (1) {
  }
}

void s_trap_handler(uint64_t scause, uint64_t sepc, uint64_t sstatus) {
  if (trap_seen != 0) {
    fail("unexpected second S trap\n");
  }
  if (scause != 9) {
    fail("bad scause for S ecall\n");
  }
  if ((sstatus & SSTATUS_SIE) != 0) {
    fail("SIE not cleared on S trap\n");
  }
  if ((sstatus & SSTATUS_SPIE) == 0) {
    fail("SPIE not saved on S trap\n");
  }
  if ((sstatus & SSTATUS_SPP) == 0) {
    fail("SPP not saved as S on S trap\n");
  }
  trap_seen = 1;
  csr_write_sepc(sepc + 4);
}

static void s_mode_main(void) {
  csr_set_sstatus(SSTATUS_SIE);
  asm volatile("ecall");

  if (trap_seen != 1) {
    fail("S trap handler was not called\n");
  }

  uint64_t sstatus = csr_read_sstatus();
  if ((sstatus & SSTATUS_SIE) == 0) {
    fail("SIE not restored by sret\n");
  }
  if ((sstatus & SSTATUS_SPIE) == 0) {
    fail("SPIE not set by sret\n");
  }
  if ((sstatus & SSTATUS_SPP) != 0) {
    fail("SPP not cleared by sret\n");
  }

  uart_puts("S-mode delegated ecall test passed\n");
  while (1) {
  }
}

int main(void) {
  csr_write_mtvec((uint64_t)(uintptr_t)m_trap_entry);
  csr_write_stvec((uint64_t)(uintptr_t)s_trap_entry);
  csr_write_medeleg(1ULL << 9);

  uint64_t mstatus = csr_read_mstatus();
  mstatus = (mstatus & ~MSTATUS_MPP_MASK) | MSTATUS_MPP_S;
  csr_write_mstatus(mstatus);
  csr_write_mepc((uint64_t)(uintptr_t)s_mode_main);
  asm volatile("mret");

  while (1) {
  }
  return 0;
}

char unexpected_m_trap_msg[] = "unexpected M trap\n";
