`ifdef VERILATOR
`include "include/common.sv"
`include "include/csr.sv"
`endif

// TrapUnit: Trap 子系统顶层编排模块
// - 同步路径：ExceptionUnit 在 EX 阶段判断异常/mret，直接输出给 CsrFile。
// - 异步路径：InterruptFrontEnd 在 IF 视角评估中断条件，并通过 AsyncTrapSync 打拍输出。
// - 本模块本身不做优先级仲裁，只做“聚合与分发”，以保持职责单一。
module TrapUnit import common::*; import pipeline::*; import csr_pkg::*;(
    input  logic        clk,
    input  logic        reset,
    // 来自 EX 阶段的同步异常判定输入
    input  id_ex_t      id_ex_in,
    input  logic        instr_addr_misaligned,
    input  logic        data_addr_misaligned,
    input  u64          jump_target_raw,
    input  u64          alu_result,
    // 当前 CSR 快照（中断评估需要 mstatus/mie/priv_mode）
    input  csr_state_t  csr_state,
    // 来自 IF/ID 的取指上下文（异步中断记录 mepc 使用）
    input  logic        if_valid,
    input  u64          if_pc,
    // 外部三类中断输入
    input  logic        trint,
    input  logic        swint,
    input  logic        exint,
    // 同步 trap 输出（给 CsrFile trap_valid/trap_is_mret 路径）
    output logic        trap_valid,
    output logic        trap_is_interrupt,
    output logic        trap_is_mret,
    output logic        trap_is_sret,
    output u64          trap_cause,
    output u64          trap_tval,
    output u64          trap_pc,
    // 异步 trap 输出（给 Execute jump/flush 与 CsrFile async_trap 路径）
    output async_trap_t async_trap
);
    // TrapUnit 汇聚同步异常/mret 与外部中断路径
    ExceptionUnit exception_unit_inst (
        .id_ex_in(id_ex_in),
        .instr_addr_misaligned(instr_addr_misaligned),
        .data_addr_misaligned(data_addr_misaligned),
        .jump_target_raw(jump_target_raw),
        .alu_result(alu_result),
        .priv_mode(csr_state.priv_mode),
        .trap_valid(trap_valid),
        .trap_is_interrupt(trap_is_interrupt),
        .trap_is_mret(trap_is_mret),
        .trap_is_sret(trap_is_sret),
        .trap_cause(trap_cause),
        .trap_tval(trap_tval),
        .trap_pc(trap_pc)
    );

    InterruptFrontEnd interrupt_frontend_inst (
        .clk(clk),
        .reset(reset),
        .csr_state(csr_state),
        .if_valid(if_valid),
        .if_pc(if_pc),
        .trint(trint),
        .swint(swint),
        .exint(exint),
        .async_trap(async_trap)
    );
endmodule
