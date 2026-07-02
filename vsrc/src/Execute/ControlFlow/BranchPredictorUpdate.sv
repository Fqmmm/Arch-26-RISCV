`ifdef VERILATOR
`include "include/common.sv"
`include "include/pipeline.sv"
`endif

module BranchPredictorUpdate import common::*; import pipeline::*;(
    input  id_ex_t id_ex_in,
    input  logic   cf_valid,
    input  logic   cf_taken,
    input  u64     cf_next_pc,
    input  logic   trap_jump,
    input  logic   csr_flush,
    input  logic   data_addr_misaligned,

    output logic   update_valid,
    output u64     update_pc,
    output u32     update_instr,
    output logic [2:0] update_instr_len,
    output logic   update_is_branch,
    output logic   update_taken,
    output u64     update_target,
    output logic   update_is_call,
    output logic   update_is_ret
);
    // RISC-V 调用约定里 x1(ra) 和 x5(t0) 都可能作为 link register。
    assign update_is_call = id_ex_in.valid &&
                            (id_ex_in.ctrl.is_jal || id_ex_in.ctrl.is_jalr) &&
                            (id_ex_in.rd_addr == 5'd1 || id_ex_in.rd_addr == 5'd5);
    assign update_is_ret = id_ex_in.valid &&
                           id_ex_in.ctrl.is_jalr &&
                           id_ex_in.rd_addr == 5'd0 &&
                           (id_ex_in.rs1_addr == 5'd1 || id_ex_in.rs1_addr == 5'd5);

    // 只用真正完成控制流判定的普通跳转/分支训练预测器，trap/CSR flush 不参与。
    assign update_valid = cf_valid && !trap_jump && !csr_flush && !data_addr_misaligned;
    assign update_pc = id_ex_in.pc;
    assign update_instr = id_ex_in.instr;
    assign update_instr_len = id_ex_in.instr_len;
    assign update_is_branch = id_ex_in.ctrl.is_branch;
    assign update_taken = cf_taken;
    assign update_target = cf_next_pc;
endmodule
