`ifdef VERILATOR
`include "include/common.sv"
`endif

module ImmGen import common::*; import pipeline::*;(
    input  u32        instr,
    input  imm_type_t imm_type,
    output u64        imm
);
    always_comb begin
        case (imm_type)
            IMM_I: imm = {{52{instr[31]}}, instr[31:20]};
            IMM_S: imm = {{52{instr[31]}}, instr[31:25], instr[11:7]};
            IMM_B: imm = {{51{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
            IMM_U: imm = {{32{instr[31]}}, instr[31:12], 12'b0};
            IMM_J: imm = {{43{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
            default: imm = '0;
        endcase
    end
endmodule