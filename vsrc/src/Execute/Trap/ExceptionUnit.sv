`ifdef VERILATOR
`include "include/common.sv"
`endif

// ExceptionUnit: EX 阶段同步异常与 mret 判定单元（纯组合逻辑）
// 说明：
// 1. trap_is_interrupt 在本模块恒为 0；中断由 InterruptFrontEnd 单独处理。
// 2. trap_pc 默认取当前指令 pc；指令地址不对齐时改为故障跳转目标。
// 3. 优先级通过 if/else-if 固化，避免同拍多种异常同时写 CSR。
module ExceptionUnit import common::*; import pipeline::*;(
    // EX 阶段指令与控制信息
    input  id_ex_t id_ex_in,
    // 由 Execute 其它逻辑提前算好的异常条件
    input  logic   instr_addr_misaligned,
    input  logic   data_addr_misaligned,
    // 辅助信息：异常现场和 tval 来源
    input  u64     jump_target_raw,
    input  u64     alu_result,
    // ecall cause 依赖当前特权级
    input  u2      priv_mode,
    // 输出到 CsrFile 的 trap 元信息
    output logic   trap_valid,
    output logic   trap_is_interrupt,
    output logic   trap_is_mret,
    output logic   trap_is_sret,
    output u64     trap_cause,
    output u64     trap_tval,
    output u64     trap_pc
);
    // EX 阶段同步异常/mret 判定：
    // mret > instr_addr_misaligned > illegal > data_addr_misaligned > ecall
    always_comb begin
        trap_valid = 1'b0;
        trap_is_interrupt = 1'b0;
        trap_is_mret = 1'b0;
        trap_is_sret = 1'b0;
        trap_cause = '0;
        trap_tval = '0;
        trap_pc = id_ex_in.pc;

        if (id_ex_in.valid) begin
            // xret 不是异常，不置 trap_valid；只通过 trap_is_*ret 触发返回流程
            if (id_ex_in.ctrl.is_mret) begin
                trap_is_mret = 1'b1;
            end else if (id_ex_in.ctrl.is_sret) begin
                trap_is_sret = 1'b1;
            end else if (instr_addr_misaligned) begin
                // 指令地址不对齐：mepc/tval 指向故障目标地址
                trap_valid = 1'b1;
                trap_pc = jump_target_raw;
                trap_cause = 64'd0;
                trap_tval = jump_target_raw;
            end else if (id_ex_in.ctrl.is_illegal) begin
                // 非法指令：tval 记录原始指令编码（低 32 位）
                trap_valid = 1'b1;
                trap_cause = 64'd2;
                trap_tval = {32'b0, id_ex_in.is_rvc ? {16'b0, id_ex_in.raw_instr[15:0]} : id_ex_in.instr};
            end else if (data_addr_misaligned) begin
                // 访存地址不对齐：load=4, store=6；tval 记录访问地址
                trap_valid = 1'b1;
                trap_cause = id_ex_in.ctrl.mem_re ? 64'd4 : 64'd6;
                trap_tval = alu_result;
            end else if (id_ex_in.ctrl.is_ecall) begin
                // ecall：U=8, S=9, M=11
                trap_valid = 1'b1;
                unique case (priv_mode)
                    2'b11: trap_cause = 64'd11;
                    2'b01: trap_cause = 64'd9;
                    default: trap_cause = 64'd8;
                endcase
            end
        end
    end
endmodule
