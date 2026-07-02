#include <stdint.h>

#define UART_BASE 0x40600000UL
#define UART_TX   (UART_BASE + 0x4)
#define UART_STAT (UART_BASE + 0x8)

#define SATP_MODE_SV39 8ULL
#define USER_BASE      0x0000000000400000ULL
#define LOAD_FAULT_VA  0x0000000000500000ULL
#define STORE_FAULT_VA 0x0000000000600000ULL
#define INST_FAULT_VA  0x0000000000700000ULL

#define PTE_V 0x001ULL
#define PTE_R 0x002ULL
#define PTE_W 0x004ULL
#define PTE_X 0x008ULL
#define PTE_U 0x010ULL

extern char __user_text_start[];
extern void trap_entry(void);
extern void user_load_fault_entry(void);
extern void user_store_fault_entry(void);

static uint64_t root_pt[512] __attribute__((aligned(4096)));
static uint64_t l1_pt[512] __attribute__((aligned(4096)));
static uint64_t l0_pt[512] __attribute__((aligned(4096)));
static volatile int test_step;

static inline void csr_write_mtvec(uint64_t x) { asm volatile("csrw mtvec, %0" :: "r"(x)); }
static inline void csr_write_mepc(uint64_t x) { asm volatile("csrw mepc, %0" :: "r"(x)); }
static inline void csr_write_satp(uint64_t x) { asm volatile("csrw satp, %0" :: "r"(x)); }
static inline uint64_t csr_read_mstatus(void) { uint64_t x; asm volatile("csrr %0, mstatus" : "=r"(x)); return x; }
static inline void csr_write_mstatus(uint64_t x) { asm volatile("csrw mstatus, %0" :: "r"(x)); }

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

static uint64_t make_pte(uint64_t pa, uint64_t flags) {
  return ((pa >> 12) << 10) | flags;
}

static void zero_page(uint64_t *page) {
  for (int i = 0; i < 512; i++) {
    page[i] = 0;
  }
}

static uint64_t user_va(void *label) {
  return USER_BASE + ((uint64_t)(uintptr_t)label - (uint64_t)(uintptr_t)__user_text_start);
}

static void map_user_text(void) {
  zero_page(root_pt);
  zero_page(l1_pt);
  zero_page(l0_pt);

  uint64_t va = USER_BASE;
  uint64_t pa = (uint64_t)(uintptr_t)__user_text_start;
  uint64_t vpn2 = (va >> 30) & 0x1ff;
  uint64_t vpn1 = (va >> 21) & 0x1ff;
  uint64_t vpn0 = (va >> 12) & 0x1ff;

  root_pt[vpn2] = make_pte((uint64_t)(uintptr_t)l1_pt, PTE_V);
  l1_pt[vpn1] = make_pte((uint64_t)(uintptr_t)l0_pt, PTE_V);
  l0_pt[vpn0] = make_pte(pa, PTE_V | PTE_R | PTE_X | PTE_U);
}

static void enter_user(uint64_t user_pc) {
  uint64_t mstatus = csr_read_mstatus();
  mstatus &= ~(3ULL << 11);
  csr_write_mstatus(mstatus);
  csr_write_mepc(user_pc);
  asm volatile("mret");
}

void m_trap_handler(uint64_t mcause, uint64_t mepc, uint64_t mtval) {
  if (test_step == 0 && mcause == 13 && mtval == LOAD_FAULT_VA) {
    uart_puts("load page fault ok\n");
    test_step = 1;
    csr_write_mepc(user_va(user_store_fault_entry));
    return;
  }

  if (test_step == 1 && mcause == 15 && mtval == STORE_FAULT_VA) {
    uart_puts("store page fault ok\n");
    test_step = 2;
    csr_write_mepc(INST_FAULT_VA);
    return;
  }

  if (test_step == 2 && mcause == 12 && mtval == INST_FAULT_VA) {
    uart_puts("instruction page fault ok\n");
    uart_puts("page fault test passed\n");
    while (1) {
    }
  }

  (void)mepc;
  uart_puts("page fault test failed\n");
  while (1) {
  }
}

__attribute__((section(".user_text"), naked, aligned(4))) void user_load_fault_entry(void) {
  asm volatile(
      "li t0, 0x500000\n"
      "ld t1, 0(t0)\n"
      "j .\n");
}

__attribute__((section(".user_text"), naked, aligned(4))) void user_store_fault_entry(void) {
  asm volatile(
      "li t0, 0x600000\n"
      "sd zero, 0(t0)\n"
      "j .\n");
}

int main(void) {
  csr_write_mtvec((uint64_t)(uintptr_t)trap_entry);
  map_user_text();
  csr_write_satp((SATP_MODE_SV39 << 60) | (((uint64_t)(uintptr_t)root_pt) >> 12));
  test_step = 0;
  enter_user(user_va(user_load_fault_entry));
  while (1) {
  }
  return 0;
}
