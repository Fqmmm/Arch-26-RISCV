    .option norvc
    .section .text
    .globl _start

_start:
    li      t0, 0x6000
    csrs    mstatus, t0
    la      s0, data

    flw     f1, 0(s0)
    flw     f2, 4(s0)
    flw     f3, 8(s0)
    flw     f4, 12(s0)
    fld     f11, 16(s0)
    fld     f12, 24(s0)
    fld     f13, 32(s0)
    fld     f14, 40(s0)

    fadd.s  f5, f1, f2
    fmv.x.w t1, f5
    li      t2, 0x40700000
    sext.w  t2, t2
    bne     t1, t2, fail

    fsub.s  f5, f2, f1
    fmv.x.w t1, f5
    li      t2, 0x3f400000
    sext.w  t2, t2
    bne     t1, t2, fail

    fmul.s  f5, f1, f2
    fmv.x.w t1, f5
    li      t2, 0x40580000
    sext.w  t2, t2
    bne     t1, t2, fail

    fdiv.s  f5, f2, f1
    fmv.x.w t1, f5
    li      t2, 0x3fc00000
    sext.w  t2, t2
    bne     t1, t2, fail

    fsqrt.s f5, f2
    fmv.x.w t1, f5
    li      t2, 0x3fc00000
    sext.w  t2, t2
    bne     t1, t2, fail

    fmadd.s f5, f1, f4, f3
    fmv.x.w t1, f5
    li      t2, 0x40600000
    sext.w  t2, t2
    bne     t1, t2, fail

    fmsub.s f5, f2, f4, f1
    fmv.x.w t1, f5
    li      t2, 0x40400000
    sext.w  t2, t2
    bne     t1, t2, fail

    fsgnjn.s f5, f1, f1
    fmv.x.w t1, f5
    li      t2, 0xbfc00000
    sext.w  t2, t2
    bne     t1, t2, fail

    fmin.s  f5, f1, f2
    fmv.x.w t1, f5
    li      t2, 0x3fc00000
    sext.w  t2, t2
    bne     t1, t2, fail

    flt.s   t1, f1, f2
    li      t2, 1
    bne     t1, t2, fail
    fle.s   t1, f2, f2
    bne     t1, t2, fail
    feq.s   t1, f1, f2
    bnez    t1, fail

    li      t0, 42
    fcvt.s.w f5, t0
    fmv.x.w t1, f5
    li      t2, 0x42280000
    sext.w  t2, t2
    bne     t1, t2, fail

    fcvt.w.s t1, f4
    li      t2, 2
    bne     t1, t2, fail

    fmv.w.x f5, t0
    fmv.x.w t1, f5
    sext.w  t2, t0
    bne     t1, t2, fail

    fadd.d  f15, f11, f12
    fmv.x.d t1, f15
    li      t2, 0x400e000000000000
    bne     t1, t2, fail

    fmul.d  f15, f11, f12
    fmv.x.d t1, f15
    li      t2, 0x400b000000000000
    bne     t1, t2, fail

    fdiv.d  f15, f12, f11
    fmv.x.d t1, f15
    li      t2, 0x3ff8000000000000
    bne     t1, t2, fail

    fsqrt.d f15, f12
    fmv.x.d t1, f15
    li      t2, 0x3ff8000000000000
    bne     t1, t2, fail

    fmadd.d f15, f11, f14, f13
    fmv.x.d t1, f15
    li      t2, 0x400c000000000000
    bne     t1, t2, fail

    fcvt.d.s f15, f1
    fmv.x.d t1, f15
    li      t2, 0x3ff8000000000000
    bne     t1, t2, fail

    fcvt.s.d f5, f11
    fmv.x.w t1, f5
    li      t2, 0x3fc00000
    sext.w  t2, t2
    bne     t1, t2, fail

    fcvt.l.d t1, f14
    li      t2, 2
    bne     t1, t2, fail

    li      t0, 0x4008000000000000
    fmv.d.x f15, t0
    fmv.x.d t1, f15
    bne     t1, t0, fail

    fclass.d t1, f15
    li      t2, 0x40
    bne     t1, t2, fail

    flw     f6, 48(s0)
    fclass.s t1, f6
    li      t2, 0x80
    bne     t1, t2, fail

    fsw     f1, 64(s0)
    flw     f7, 64(s0)
    fmv.x.w t1, f7
    li      t2, 0x3fc00000
    sext.w  t2, t2
    bne     t1, t2, fail

    fsd     f11, 72(s0)
    fld     f16, 72(s0)
    fmv.x.d t1, f16
    li      t2, 0x3ff8000000000000
    bne     t1, t2, fail

    fsflags zero
    flw     f8, 52(s0)
    fdiv.s  f9, f1, f8
    frflags t1
    li      t2, 0x08
    bne     t1, t2, fail

pass:
    li      a0, 0
    ebreak

fail:
    li      a0, 1
    ebreak

    .section .data
    .align 3
data:
    .word   0x3fc00000
    .word   0x40100000
    .word   0x3f000000
    .word   0x40000000
    .dword  0x3ff8000000000000
    .dword  0x4002000000000000
    .dword  0x3fe0000000000000
    .dword  0x4000000000000000
    .word   0x7f800000
    .word   0x00000000
    .word   0
    .word   0
    .dword  0
    .dword  0
    .dword  0
