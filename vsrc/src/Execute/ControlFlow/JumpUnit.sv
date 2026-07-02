`ifdef VERILATOR
`include "include/common.sv"
`endif

// 跳转单元：计算 jal/jalr/branch 的返回地址和跳转目标地址
module JumpUnit import common::*;(
    input  u64         pc,           // 当前PC
    input  logic [2:0] instr_len,
    input  u64         imm,          // 立即数
    input  u64         rs1_data,     // rs1数据（用于jalr）
    input  logic       is_jal,       // jal指令标志
    input  logic       is_jalr,      // jalr指令标志
    input  logic       is_branch,    // 分支指令标志
    input  logic       branch_taken, // 分支条件成立
    input  logic       valid,        // 指令有效
    output u64         ret_addr,     // 返回地址（PC+4）
    output u64         jump_target,  // 跳转目标地址
    output logic       jump_en       // 跳转使能
);

    // 计算jal/jalr的返回地址
    assign ret_addr = pc + {61'b0, instr_len};

    // 计算jal/jalr跳转的目标地址
    // jal/branch: PC + imm
    // jalr: (rs1 + imm) & ~1，清除最低位确保地址是偶数
    assign jump_target = (is_jal || is_branch) ? (pc + imm) :
                         is_jalr ? ((rs1_data + imm) & ~64'b1) :
                         '0;

    // 跳转使能
    assign jump_en = valid && (
        is_jal ||
        is_jalr ||
        (is_branch && branch_taken)
    );

endmodule
