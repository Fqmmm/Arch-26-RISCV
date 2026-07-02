    .option rvc
    .option norelax
    .section .text
    .globl _start

.macro check reg, value
    li      t6, \value
    bne     \reg, t6, fail
.endm

_start:
    la      sp, stack_top

    c.nop
    c.li    s0, 7
    c.addi  s0, 5
    check   s0, 12
    c.addiw s0, -2
    check   s0, 10

    c.lui   s1, 1
    c.addi  s1, -1
    check   s1, 4095

    c.addi16sp sp, -16
    addi    t0, zero, 0x55
    c.sdsp  t0, 0(sp)
    c.ldsp  t1, 0(sp)
    check   t1, 0x55
    c.swsp  t0, 8(sp)
    c.lwsp  t2, 8(sp)
    check   t2, 0x55
    c.addi16sp sp, 16

    c.addi4spn a0, sp, 16
    c.sd    s1, 0(a0)
    c.ld    a1, 0(a0)
    check   a1, 4095
    c.sw    s1, 8(a0)
    c.lw    a2, 8(a0)
    check   a2, 4095

    c.mv    a3, a2
    c.add   a3, a2
    check   a3, 8190
    c.sub   a3, a2
    check   a3, 4095
    c.xor   a3, a2
    check   a3, 0
    c.or    a3, a2
    check   a3, 4095
    c.andi  a3, 0xf
    check   a3, 15
    c.slli  a3, 2
    check   a3, 60
    c.srli  a3, 1
    check   a3, 30
    c.srai  a3, 1
    check   a3, 15

    c.li    a4, 9
    c.li    a5, 4
    c.subw  a4, a5
    check   a4, 5
    c.addw  a4, a5
    check   a4, 9

    c.li    a3, 0
    c.beqz  a3, 1f
    j       fail
1:
    c.li    a3, 1
    c.bnez  a3, 2f
    j       fail
2:
    c.j     3f
    j       fail
3:
    jal     ra, rvc_ret
    check   a0, 0x123

    li      s0, 0x1122334455667788
    fmv.d.x fa0, s0
    c.addi4spn a0, sp, 32
    c.fsdsp fa0, 0(sp)
    c.fldsp fa1, 0(sp)
    fmv.x.d t1, fa1
    bne     t1, s0, fail
    c.fsd   fa0, 0(a0)
    c.fld   fa1, 0(a0)
    fmv.x.d t1, fa1
    bne     t1, s0, fail

pass:
    li      a0, 0
    ebreak

rvc_ret:
    li      a0, 0x123
    c.jr    ra

fail:
    li      a0, 1
    ebreak

    .section .bss
    .align 4
stack:
    .space 256
stack_top:
