    .option norvc
    .option arch, +zba, +zbb, +zbs
    .section .text
    .globl _start

.macro check reg, value
    li      t6, \value
    bne     \reg, t6, fail
.endm

_start:
    li      t0, 0x10
    li      t1, 3
    sh1add  t2, t0, t1
    check   t2, 0x23
    sh2add  t2, t0, t1
    check   t2, 0x43
    sh3add  t2, t0, t1
    check   t2, 0x83

    li      t0, -1
    li      t1, 5
    add.uw  t2, t0, t1
    check   t2, 0x100000004
    li      t0, 0x80000000
    sh1add.uw t2, t0, zero
    check   t2, 0x100000000
    sh2add.uw t2, t0, zero
    check   t2, 0x200000000
    sh3add.uw t2, t0, zero
    check   t2, 0x400000000
    slli.uw t2, t0, 3
    check   t2, 0x400000000

    li      t0, 0xc
    li      t1, 0xa
    andn    t2, t0, t1
    check   t2, 0x4
    orn     t2, t0, t1
    check   t2, -3
    xnor    t2, t0, t1
    check   t2, -7

    clz     t2, zero
    check   t2, 64
    li      t0, 0x10
    clz     t2, t0
    check   t2, 59
    ctz     t2, t0
    check   t2, 4
    li      t0, 0xf0f
    cpop    t2, t0
    check   t2, 8
    clzw    t2, zero
    check   t2, 32
    li      t0, 0x80000000
    ctzw    t2, t0
    check   t2, 31
    li      t0, -1
    cpopw   t2, t0
    check   t2, 32

    li      t0, -2
    li      t1, 1
    min     t2, t0, t1
    check   t2, -2
    max     t2, t0, t1
    check   t2, 1
    minu    t2, t0, t1
    check   t2, 1
    maxu    t2, t0, t1
    check   t2, -2

    li      t0, 0x80
    sext.b  t2, t0
    check   t2, -128
    li      t0, 0x8001
    sext.h  t2, t0
    check   t2, 0xffffffffffff8001
    zext.h  t2, t0
    check   t2, 0x8001

    li      t0, 0x8000000000000001
    li      t1, 1
    rol     t2, t0, t1
    check   t2, 3
    li      t0, 1
    ror     t2, t0, t1
    check   t2, 0x8000000000000000
    li      t0, 8
    rori    t2, t0, 1
    check   t2, 4

    li      t0, 0x80000001
    rolw    t2, t0, t1
    check   t2, 3
    li      t0, 1
    rorw    t2, t0, t1
    check   t2, 0xffffffff80000000
    li      t0, 8
    roriw   t2, t0, 1
    check   t2, 4

    li      t0, 0x0001000200000003
    orc.b   t2, t0
    check   t2, 0x00ff00ff000000ff
    li      t0, 0x0123456789abcdef
    rev8    t2, t0
    check   t2, 0xefcdab8967452301

    li      t0, 0
    li      t1, 63
    bset    t2, t0, t1
    check   t2, 0x8000000000000000
    li      t0, -1
    bclr    t2, t0, t1
    check   t2, 0x7fffffffffffffff
    li      t0, 0
    li      t1, 5
    binv    t2, t0, t1
    check   t2, 32
    bext    t2, t2, t1
    check   t2, 1

    li      t0, 0
    bseti   t2, t0, 40
    check   t2, 0x10000000000
    li      t0, -1
    bclri   t2, t0, 40
    check   t2, 0xfffffeffffffffff
    li      t0, 0
    binvi   t2, t0, 40
    check   t2, 0x10000000000
    bexti   t2, t2, 40
    check   t2, 1

pass:
    li      a0, 0
    ebreak

fail:
    li      a0, 1
    ebreak
