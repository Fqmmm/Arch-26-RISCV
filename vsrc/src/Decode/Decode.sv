`ifdef VERILATOR
`include "include/common.sv"
`endif

module Decode import common::*; import pipeline::*;(
    input  logic   clk, reset, 
    input  if_id_t if_id_in,
    input  u64     rs1_data,
    input  u64     rs2_data,
    input  u64     frs1_data,
    input  u64     frs2_data,
    input  u64     frs3_data,
    output id_ex_t id_ex_out
);
    u32 instr;
    assign instr = if_id_in.instr;

    // 提取 field
    u7 opcode    = instr[6:0];
    u3 funct3    = instr[14:12];
    u7 funct7    = instr[31:25];
    u5 rs1_addr  = instr[19:15];
    u5 rs2_addr  = instr[24:20];
    u5 rs3_addr  = instr[31:27];
    u5 rd_addr   = instr[11:7];
    u12 csr_addr = instr[31:20];
    u5 csr_uimm  = instr[19:15];

    // 控制信号和立即数
    ctrl_t ctrl;
    u64 imm;

    // 获取控制信号
    Control control_inst (
        .instr(instr),
        .ctrl(ctrl)
    );

    // 获取立即数
    ImmGen imm_gen_inst (
        .instr(instr),
        .imm_type(ctrl.imm_type),
        .imm(imm)
    );

    // 传送给 ID/Ex 寄存器
    assign id_ex_out.valid    = if_id_in.valid;
    assign id_ex_out.pc       = if_id_in.pc;
    assign id_ex_out.instr    = if_id_in.instr;
    assign id_ex_out.raw_instr = if_id_in.raw_instr;
    assign id_ex_out.instr_len = if_id_in.instr_len;
    assign id_ex_out.is_rvc   = if_id_in.is_rvc;
    assign id_ex_out.rs1_data = rs1_data;
    assign id_ex_out.rs2_data = rs2_data;
    assign id_ex_out.frs1_data = frs1_data;
    assign id_ex_out.frs2_data = frs2_data;
    assign id_ex_out.frs3_data = frs3_data;
    assign id_ex_out.imm      = imm;
    assign id_ex_out.rs1_addr = rs1_addr;
    assign id_ex_out.rs2_addr = rs2_addr;
    assign id_ex_out.rs3_addr = rs3_addr;
    assign id_ex_out.rd_addr  = rd_addr;
    assign id_ex_out.csr_addr = csr_addr;
    assign id_ex_out.csr_uimm = csr_uimm;
    assign id_ex_out.ctrl     = ctrl;
    assign id_ex_out.pred_taken  = if_id_in.pred_taken;
    assign id_ex_out.pred_target = if_id_in.pred_target;
    assign id_ex_out.pred_valid  = if_id_in.pred_valid;
    assign id_ex_out.hit_ras     = if_id_in.hit_ras;

endmodule
