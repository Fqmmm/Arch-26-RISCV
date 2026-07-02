`ifndef __CORE_SV
`define __CORE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/csr.sv"
`endif

module core import common::*; import pipeline::*; import csr_pkg::*;(
    input  logic       clk, reset,
    output ibus_req_t  ireq,
    input  ibus_resp_t iresp,
    output dbus_req_t  dreq,
    input  dbus_resp_t dresp,
    input  logic       trint, swint, exint,

    output u64         satp,
    output u2          priv_mode,
    output u64         pmpaddr0,
    output u64         pmpcfg0,
    input  logic       skip,
    input  mmu_fault_t mmu_fault
);
    // 流水线寄存器
    if_id_t  if_id_cur, if_id_next;
    id_ex_t  id_ex_cur, id_ex_next;
    ex_mem_t ex_mem_cur, ex_mem_next;
    mem_wb_t mem_wb_cur, mem_wb_next;

    // 冒险控制信号
    hazard_ctrl_t hazard_ctrl;
    logic mdu_busy;
    logic mem_busy;
    logic atomic_mem_busy;

    // 跳转
    logic jump_en;
    u64   jump_target;
    csr_state_t csr_state;
    logic bp_update_valid;
    u64   bp_update_pc;
    u32   bp_update_instr;
    logic [2:0] bp_update_instr_len;
    logic bp_update_is_branch;
    logic bp_update_taken;
    u64   bp_update_target;
    logic bp_update_is_call;
    logic bp_update_is_ret;
    logic suppress_fetch_fault;

    // 数据通路信号
    u64 rs1_data, rs2_data;
    u64 frs1_data, frs2_data, frs3_data;
    u64 regs_nxt [31:0];
    u64 fregs_nxt [31:0];

    // 转发信号
    forward_t forward_a, forward_b;

    assign satp = csr_state.satp;
    assign priv_mode = csr_state.priv_mode;
    assign pmpaddr0 = csr_state.pmpaddr0;
    assign pmpcfg0 = csr_state.pmpcfg0;
    assign atomic_mem_busy = mem_busy && ex_mem_cur.valid && ex_mem_cur.ctrl.is_atomic;

    // 流水线寄存器
    PipelineReg #(.T(if_id_t)) if_id_reg (
        .clk, .reset,
        .stall(hazard_ctrl.stall_IF),
        .flush(hazard_ctrl.flush_IF),
        .in(if_id_next),
        .out(if_id_cur)
    );

    PipelineReg #(.T(id_ex_t)) id_ex_reg (
        .clk, .reset,
        .stall(hazard_ctrl.stall_ID),
        .flush(hazard_ctrl.flush_ID),
        .in(id_ex_next),
        .out(id_ex_cur)
    );

    PipelineReg #(.T(ex_mem_t)) ex_mem_reg (
        .clk, .reset,
        .stall(hazard_ctrl.stall_EX),
        .flush(hazard_ctrl.flush_EX),
        .in(ex_mem_next),
        .out(ex_mem_cur)
    );

    PipelineReg #(.T(mem_wb_t)) mem_wb_reg (
        .clk, .reset,
        .stall(hazard_ctrl.stall_MEM),
        .flush(hazard_ctrl.flush_MEM),
        .in(mem_wb_next),
        .out(mem_wb_cur)
    );

    // Fetch: 标准 ibus 直连
    Fetch fetch_inst (
        .clk(clk), .reset(reset),
        .stall(hazard_ctrl.stall_IF),
        .flush(hazard_ctrl.flush_IF),
        .ibus_req(ireq),
        .ibus_resp(iresp),
        .fetch_page_fault(mmu_fault.valid && mmu_fault.is_fetch),
        .suppress_fetch_fault(suppress_fetch_fault),
        .if_id_out(if_id_next),
        .jump_en(jump_en),
        .jump_target(jump_target),
        .bp_update_valid(bp_update_valid),
        .bp_update_pc(bp_update_pc),
        .bp_update_instr(bp_update_instr),
        .bp_update_instr_len(bp_update_instr_len),
        .bp_update_is_branch(bp_update_is_branch),
        .bp_update_taken(bp_update_taken),
        .bp_update_target(bp_update_target),
        .bp_update_is_call(bp_update_is_call),
        .bp_update_is_ret(bp_update_is_ret)
    );

    // Decode
    Decode decode_inst (
        .clk(clk), .reset(reset),
        .if_id_in(if_id_cur),
        .rs1_data(rs1_data),
        .rs2_data(rs2_data),
        .frs1_data(frs1_data),
        .frs2_data(frs2_data),
        .frs3_data(frs3_data),
        .id_ex_out(id_ex_next)
    );

    // Register File
    RegFile regfile_inst (
        .clk(clk), .rst(reset),
        .raddr1(if_id_cur.instr[19:15]),
        .raddr2(if_id_cur.instr[24:20]),
        .waddr(mem_wb_cur.wb_addr),
        .wdata(mem_wb_cur.wb_data),
        .we(mem_wb_cur.reg_we),
        .rdata1(rs1_data),
        .rdata2(rs2_data),
        .regs_nxt(regs_nxt)
    );

    FRegFile fregfile_inst (
        .clk(clk), .rst(reset),
        .raddr1(if_id_cur.instr[19:15]),
        .raddr2(if_id_cur.instr[24:20]),
        .raddr3(if_id_cur.instr[31:27]),
        .waddr(mem_wb_cur.fp_wb_addr),
        .wdata(mem_wb_cur.fp_wb_data),
        .we(mem_wb_cur.fp_reg_we),
        .rdata1(frs1_data),
        .rdata2(frs2_data),
        .rdata3(frs3_data),
        .regs_nxt(fregs_nxt)
    );

    // Execute
    Execute execute_inst (
        .clk(clk), .reset(reset),
        .id_ex_in(id_ex_cur),
        .if_valid(if_id_cur.valid),
        .if_pc(if_id_cur.pc),
        .trint(atomic_mem_busy ? 1'b0 : trint),
        .swint(atomic_mem_busy ? 1'b0 : swint),
        .exint(atomic_mem_busy ? 1'b0 : exint),
        .forward_a(forward_a),
        .forward_b(forward_b),
        .ex_mem_result(ex_mem_cur.exe_result),
        .mem_wb_result(mem_wb_cur.wb_data),
        .page_fault_valid(mmu_fault.valid),
        .page_fault_is_fetch(mmu_fault.is_fetch),
        .suppress_fetch_page_fault(suppress_fetch_fault),
        .page_fault_pc(mmu_fault.is_fetch ? mmu_fault.tval : ex_mem_cur.pc),
        .page_fault_cause(mmu_fault.cause),
        .page_fault_tval(mmu_fault.tval),
        .ex_mem_out(ex_mem_next),
        .mdu_busy(mdu_busy),
        .jump_en(jump_en),
        .jump_target(jump_target),
        .bp_update_valid(bp_update_valid),
        .bp_update_pc(bp_update_pc),
        .bp_update_instr(bp_update_instr),
        .bp_update_instr_len(bp_update_instr_len),
        .bp_update_is_branch(bp_update_is_branch),
        .bp_update_taken(bp_update_taken),
        .bp_update_target(bp_update_target),
        .bp_update_is_call(bp_update_is_call),
        .bp_update_is_ret(bp_update_is_ret),
        .csr_state(csr_state)
    );

    // Memory: 标准 dbus 直连
    Memory memory_inst (
        .clk(clk), .reset(reset),
        .ex_mem_in(ex_mem_cur),
        .dreq(dreq),
        .dresp(dresp),
        .mem_busy(mem_busy),
        .mem_wb_out(mem_wb_next),
        .skip(skip),
        .data_page_fault(mmu_fault.valid && !mmu_fault.is_fetch)
    );

    // Hazard Unit
    HazardUnit hazard_unit (
        .mdu_busy(mdu_busy),
        .mem_busy(mem_busy),
        .hazard_ctrl(hazard_ctrl),
        .rs1_addr(id_ex_cur.rs1_addr),
        .rs2_addr(id_ex_cur.rs2_addr),
        .ex_mem_rd(ex_mem_cur.rd_addr),
        .ex_mem_we(ex_mem_cur.ctrl.reg_we && ex_mem_cur.valid),
        .mem_wb_rd(mem_wb_cur.wb_addr),
        .mem_wb_we(mem_wb_cur.reg_we),
        .ex_mem_result(ex_mem_cur.exe_result),
        .forward_a(forward_a),
        .forward_b(forward_b),
        .id_rs1_addr(id_ex_next.rs1_addr),
        .id_rs2_addr(id_ex_next.rs2_addr),
        .ex_rd_addr(id_ex_cur.rd_addr),
        .ex_is_load(id_ex_cur.valid && (id_ex_cur.ctrl.mem_re || id_ex_cur.ctrl.is_atomic)),
        .id_fp_uses_rs1(id_ex_next.ctrl.fp_ctrl.uses_rs1),
        .id_fp_uses_rs2(id_ex_next.ctrl.fp_ctrl.uses_rs2),
        .id_fp_uses_rs3(id_ex_next.ctrl.fp_ctrl.uses_rs3),
        .id_frs1_addr(id_ex_next.rs1_addr),
        .id_frs2_addr(id_ex_next.rs2_addr),
        .id_frs3_addr(id_ex_next.rs3_addr),
        .ex_fp_rd_addr(id_ex_cur.rd_addr),
        .ex_fp_we(id_ex_cur.valid && id_ex_cur.ctrl.fp_ctrl.reg_we),
        .mem_fp_rd_addr(ex_mem_cur.fp_rd_addr),
        .mem_fp_we(ex_mem_cur.valid && ex_mem_cur.ctrl.fp_ctrl.reg_we),
        .jump_en(jump_en)
    );

`ifdef VERILATOR
    DifftestInstrCommit DifftestInstrCommit(
        .clock              (clk),
        .coreid             (csr_state.mhartid[7:0]),
        .index              (0),
        .valid              (mem_wb_cur.valid),
        .pc                 (mem_wb_cur.pc),
        .instr              (mem_wb_cur.is_rvc ? {16'b0, mem_wb_cur.raw_instr[15:0]} : mem_wb_cur.instr),
        .skip               (mem_wb_cur.difftest_skip),
        .isRVC              (mem_wb_cur.is_rvc),
        .scFailed           (mem_wb_cur.valid && mem_wb_cur.ctrl.is_atomic &&
                             mem_wb_cur.ctrl.atomic_op == AMO_SC && mem_wb_cur.wb_data != 64'b0),
        .wen                (mem_wb_cur.reg_we && mem_wb_cur.wb_addr != 0),
        .wdest              ({3'b0, mem_wb_cur.wb_addr}),
        .wdata              (mem_wb_cur.wb_data)
    );

    DifftestArchIntRegState DifftestArchIntRegState (
        .clock              (clk),
        .coreid             (csr_state.mhartid[7:0]),
        .gpr_0              (regs_nxt[0]),
        .gpr_1              (regs_nxt[1]),
        .gpr_2              (regs_nxt[2]),
        .gpr_3              (regs_nxt[3]),
        .gpr_4              (regs_nxt[4]),
        .gpr_5              (regs_nxt[5]),
        .gpr_6              (regs_nxt[6]),
        .gpr_7              (regs_nxt[7]),
        .gpr_8              (regs_nxt[8]),
        .gpr_9              (regs_nxt[9]),
        .gpr_10             (regs_nxt[10]),
        .gpr_11             (regs_nxt[11]),
        .gpr_12             (regs_nxt[12]),
        .gpr_13             (regs_nxt[13]),
        .gpr_14             (regs_nxt[14]),
        .gpr_15             (regs_nxt[15]),
        .gpr_16             (regs_nxt[16]),
        .gpr_17             (regs_nxt[17]),
        .gpr_18             (regs_nxt[18]),
        .gpr_19             (regs_nxt[19]),
        .gpr_20             (regs_nxt[20]),
        .gpr_21             (regs_nxt[21]),
        .gpr_22             (regs_nxt[22]),
        .gpr_23             (regs_nxt[23]),
        .gpr_24             (regs_nxt[24]),
        .gpr_25             (regs_nxt[25]),
        .gpr_26             (regs_nxt[26]),
        .gpr_27             (regs_nxt[27]),
        .gpr_28             (regs_nxt[28]),
        .gpr_29             (regs_nxt[29]),
        .gpr_30             (regs_nxt[30]),
        .gpr_31             (regs_nxt[31])
    );

    DifftestArchFpRegState DifftestArchFpRegState (
        .clock              (clk),
        .coreid             (csr_state.mhartid[7:0]),
        .fpr_0              (fregs_nxt[0]),
        .fpr_1              (fregs_nxt[1]),
        .fpr_2              (fregs_nxt[2]),
        .fpr_3              (fregs_nxt[3]),
        .fpr_4              (fregs_nxt[4]),
        .fpr_5              (fregs_nxt[5]),
        .fpr_6              (fregs_nxt[6]),
        .fpr_7              (fregs_nxt[7]),
        .fpr_8              (fregs_nxt[8]),
        .fpr_9              (fregs_nxt[9]),
        .fpr_10             (fregs_nxt[10]),
        .fpr_11             (fregs_nxt[11]),
        .fpr_12             (fregs_nxt[12]),
        .fpr_13             (fregs_nxt[13]),
        .fpr_14             (fregs_nxt[14]),
        .fpr_15             (fregs_nxt[15]),
        .fpr_16             (fregs_nxt[16]),
        .fpr_17             (fregs_nxt[17]),
        .fpr_18             (fregs_nxt[18]),
        .fpr_19             (fregs_nxt[19]),
        .fpr_20             (fregs_nxt[20]),
        .fpr_21             (fregs_nxt[21]),
        .fpr_22             (fregs_nxt[22]),
        .fpr_23             (fregs_nxt[23]),
        .fpr_24             (fregs_nxt[24]),
        .fpr_25             (fregs_nxt[25]),
        .fpr_26             (fregs_nxt[26]),
        .fpr_27             (fregs_nxt[27]),
        .fpr_28             (fregs_nxt[28]),
        .fpr_29             (fregs_nxt[29]),
        .fpr_30             (fregs_nxt[30]),
        .fpr_31             (fregs_nxt[31])
    );

    DifftestTrapEvent DifftestTrapEvent(
        .clock              (clk),
        .coreid             (csr_state.mhartid[7:0]),
        .valid              (mem_wb_cur.valid && mem_wb_cur.instr == 32'h0010_0073),
        .code               (regs_nxt[10][2:0]),
        .pc                 (mem_wb_cur.pc),
        .cycleCnt           (0),
        .instrCnt           (0)
    );

    DifftestCSRState DifftestCSRState(
        .clock              (clk),
        .coreid             (csr_state.mhartid[7:0]),
        .priviledgeMode     (csr_state.priv_mode),
        .mstatus            (csr_state.mstatus),
        .sstatus            (csr_state.mstatus & SSTATUS_MASK),
        .mepc               (csr_state.mepc),
        .sepc               (csr_state.sepc),
        .mtval              (csr_state.mtval),
        .stval              (csr_state.stval),
        .mtvec              (csr_state.mtvec),
        .stvec              (csr_state.stvec),
        .mcause             (csr_state.mcause),
        .scause             (csr_state.scause),
        .satp               (csr_state.satp),
        .mip                (csr_state.mip),
        .mie                (csr_state.mie),
        .mscratch           (csr_state.mscratch),
        .sscratch           (csr_state.sscratch),
        .mideleg            (csr_state.mideleg),
        .medeleg            (csr_state.medeleg)
    );

`endif
endmodule
`endif
