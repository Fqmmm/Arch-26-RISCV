 `ifdef VERILATOR
 `include "include/common.sv"
 `endif

 module BranchUnit import common::*; import pipeline::*;(
     input  u64           op_a,          // rs1 的值（已转发）
     input  u64           op_b,          // rs2 的值（已转发）
     input  branch_type_t branch_type,   // 分支类型
     input  logic         is_branch,     // 是否为分支指令
     output logic         branch_taken   // 是否要执行分支指令
 );

    always_comb begin
        branch_taken = 1'b0;
        if (is_branch) begin
            case (branch_type)
                BRANCH_BEQ:  branch_taken = (op_a == op_b);
                BRANCH_BNE:  branch_taken = (op_a != op_b);
                BRANCH_BLT:  branch_taken = ($signed(op_a) < $signed(op_b));
                BRANCH_BGE:  branch_taken = ($signed(op_a) >= $signed(op_b));
                BRANCH_BLTU: branch_taken = (op_a < op_b);
                BRANCH_BGEU: branch_taken = (op_a >= op_b);
                default:     branch_taken = 1'b0;
            endcase
        end
    end

 endmodule