`ifdef VERILATOR
`include "include/common.sv"
`endif

module HazardUnit import common::*; import pipeline::*;(
    input  u5          rs1_addr,
    input  u5          rs2_addr,
    input  u5          ex_mem_rd,
    input  logic       ex_mem_we,
    input  u5          mem_wb_rd,
    input  logic       mem_wb_we,
    input  u64         ex_mem_result,
    output forward_t   forward_a,
    output forward_t   forward_b,
    input  logic mdu_busy,
    input  logic mem_busy,
    // load-use 冒险检测信号
    input  u5    id_rs1_addr,   // ID 阶段指令的 rs1
    input  u5    id_rs2_addr,   // ID 阶段指令的 rs2
    input  u5    ex_rd_addr,    // EX 阶段指令的 rd
    input  logic ex_is_load,    // EX 阶段指令是否为 load
    input  logic id_fp_uses_rs1,
    input  logic id_fp_uses_rs2,
    input  logic id_fp_uses_rs3,
    input  u5    id_frs1_addr,
    input  u5    id_frs2_addr,
    input  u5    id_frs3_addr,
    input  u5    ex_fp_rd_addr,
    input  logic ex_fp_we,
    input  u5    mem_fp_rd_addr,
    input  logic mem_fp_we,

    // 跳转相关控制信号
    input logic  jump_en,       // 跳转使能
    output hazard_ctrl_t hazard_ctrl
);

    // load-use 冒险检测：EX 阶段为 load 且 ID 阶段源寄存器依赖其目的寄存器
    logic load_use_hazard;
    logic fp_raw_hazard;
    assign load_use_hazard = ex_is_load && ex_rd_addr != 5'b0 &&
                             (ex_rd_addr == id_rs1_addr || ex_rd_addr == id_rs2_addr);
    assign fp_raw_hazard = (ex_fp_we &&
                            ((id_fp_uses_rs1 && ex_fp_rd_addr == id_frs1_addr) ||
                             (id_fp_uses_rs2 && ex_fp_rd_addr == id_frs2_addr) ||
                             (id_fp_uses_rs3 && ex_fp_rd_addr == id_frs3_addr))) ||
                           (mem_fp_we &&
                            ((id_fp_uses_rs1 && mem_fp_rd_addr == id_frs1_addr) ||
                             (id_fp_uses_rs2 && mem_fp_rd_addr == id_frs2_addr) ||
                             (id_fp_uses_rs3 && mem_fp_rd_addr == id_frs3_addr)));

    StallUnit stall_unit (
        .mdu_busy(mdu_busy),
        .mem_busy(mem_busy),
        .load_use_hazard(load_use_hazard || fp_raw_hazard),
        .jump_en(jump_en),
        .hazard_ctrl(hazard_ctrl)
    );

    ForwardingUnit forwarding_unit (
        .rs1_addr(rs1_addr),
        .rs2_addr(rs2_addr),
        .ex_mem_rd(ex_mem_rd),
        .ex_mem_we(ex_mem_we),
        .mem_wb_rd(mem_wb_rd),
        .mem_wb_we(mem_wb_we),
        .ex_mem_result(ex_mem_result),
        .forward_a(forward_a),
        .forward_b(forward_b)
    );

endmodule
