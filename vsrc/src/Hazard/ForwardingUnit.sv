`ifdef VERILATOR
`include "include/common.sv"
`endif

module ForwardingUnit import common::*; import pipeline::*;(
    input  u5          rs1_addr,
    input  u5          rs2_addr,
    input  u5          ex_mem_rd,
    input  logic       ex_mem_we,
    input  u5          mem_wb_rd,
    input  logic       mem_wb_we,
    input  u64         ex_mem_result,
    output forward_t   forward_a,
    output forward_t   forward_b
);
    always_comb begin   
             
        // Hazard A
        if (ex_mem_we && ex_mem_rd != 0 && ex_mem_rd == rs1_addr) begin     // 指令i的目的寄存器=指令i+1的源寄存器1
            forward_a = FORWARD_EX; // EX/MEM Forwarding
        end else if (mem_wb_we && mem_wb_rd != 0 && mem_wb_rd == rs1_addr) begin    // 指令i的目的寄存器=指令i+2的源寄存器1
            forward_a = FORWARD_MEM; // MEM/WB Forwarding
        end else begin
            forward_a = FORWARD_NONE;
        end

        // Hazard B
        if (ex_mem_we && ex_mem_rd != 0 && ex_mem_rd == rs2_addr) begin     // 指令i的目的寄存器=指令i+1的源寄存器2
            forward_b = FORWARD_EX;
        end else if (mem_wb_we && mem_wb_rd != 0 && mem_wb_rd == rs2_addr) begin    // 指令i的目的寄存器=指令i+1的源寄存器2
            forward_b = FORWARD_MEM;
        end else begin
            forward_b = FORWARD_NONE;
        end
    end
endmodule
