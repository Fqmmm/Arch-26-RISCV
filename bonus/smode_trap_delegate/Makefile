CROSS_COMPILE ?= riscv64-unknown-elf-
CC := $(CROSS_COMPILE)gcc
OBJCOPY := $(CROSS_COMPILE)objcopy

CFLAGS := -march=rv64im_zicsr -mabi=lp64 -mcmodel=medany -ffreestanding -fno-builtin -nostdlib -O2 -Wall -Wextra
LDFLAGS := -T linker.ld -nostdlib

all: smode_trap_test.bin

smode_trap_test.elf: start.S trap.S smode_trap_test.c linker.ld
	$(CC) $(CFLAGS) $(LDFLAGS) start.S trap.S smode_trap_test.c -o $@

smode_trap_test.bin: smode_trap_test.elf
	$(OBJCOPY) -O binary $< $@

clean:
	rm -f smode_trap_test.elf smode_trap_test.bin

.PHONY: all clean
