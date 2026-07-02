`ifdef VERILATOR
`include "include/common.sv"
`include "include/csr.sv"
`endif

// InterruptFrontEnd: 异步中断评估前端
// 职责：
// 1) 按 mstatus/mie/priv_mode 与外部中断线计算“是否应触发中断”。
// 2) 给出固定优先级的中断 cause 编码（ex > sw > timer）。
// 3) 通过 int_inflight 防抖，避免 pending 期间同一中断反复触发。
// 4) 交给 AsyncTrapSync 在时钟域中打一拍形成 async_trap。
module InterruptFrontEnd import common::*; import pipeline::*; import csr_pkg::*;(
    input  logic        clk,
    input  logic        reset,
    // CSR 快照（仅使用 priv_mode/mstatus/mie）
    input  csr_state_t  csr_state,
    // IF/ID 当前有效指令及其 pc（作为中断 mepc 记录源）
    input  logic        if_valid,
    input  u64          if_pc,
    // 外部三类中断输入
    input  logic        trint,
    input  logic        swint,
    input  logic        exint,
    output async_trap_t async_trap
);
    localparam u2 PRIV_M = 2'b11;
    localparam u2 PRIV_S = 2'b01;

    logic m_int_sw_pending;
    logic m_int_tm_pending;
    logic m_int_ex_pending;
    logic s_int_sw_pending;
    logic s_int_tm_pending;
    logic s_int_ex_pending;
    logic int_pending_any;
    logic int_inflight;
    logic int_raw;
    u64   int_cause;
    logic int_to_s;

    function automatic logic delegated_interrupt(input u64 cause);
        delegated_interrupt = (cause < 64) && csr_state.mideleg[cause[5:0]];
    endfunction

    function automatic logic interrupt_enabled_for_target(input logic target_s);
        if (target_s) begin
            interrupt_enabled_for_target = (csr_state.priv_mode < PRIV_S) ||
                                           ((csr_state.priv_mode == PRIV_S) && csr_state.mstatus[1]);
        end else begin
            interrupt_enabled_for_target = (csr_state.priv_mode < PRIV_M) ||
                                           ((csr_state.priv_mode == PRIV_M) && csr_state.mstatus[3]);
        end
    endfunction

    // pending 判定：M 级 pending 来自外部线；S 级 pending 来自 mip/sip 可写位。
    assign m_int_sw_pending = (swint === 1'b1) && csr_state.mie[3] &&
                              interrupt_enabled_for_target(delegated_interrupt(64'd3));
    assign m_int_tm_pending = (trint === 1'b1) && csr_state.mie[7] &&
                              interrupt_enabled_for_target(delegated_interrupt(64'd7));
    assign m_int_ex_pending = (exint === 1'b1) && csr_state.mie[11] &&
                              interrupt_enabled_for_target(delegated_interrupt(64'd11));
    assign s_int_sw_pending = csr_state.mip[1] && csr_state.mie[1] &&
                              interrupt_enabled_for_target(delegated_interrupt(64'd1));
    assign s_int_tm_pending = csr_state.mip[5] && csr_state.mie[5] &&
                              interrupt_enabled_for_target(delegated_interrupt(64'd5));
    assign s_int_ex_pending = csr_state.mip[9] && csr_state.mie[9] &&
                              interrupt_enabled_for_target(delegated_interrupt(64'd9));
    assign int_pending_any = m_int_ex_pending || s_int_ex_pending ||
                             m_int_sw_pending || s_int_sw_pending ||
                             m_int_tm_pending || s_int_tm_pending;

    // 原始触发条件：
    // - 中断可用
    // - 至少一种 pending
    // - 当前没有“已在处理中断”的抑制状态
    // - IF 侧存在有效指令（保证 pc 语义明确）
    assign int_raw = int_pending_any &&
                     !int_inflight &&
                     if_valid;

    // 固定中断优先级：external > software > timer；同类中 M 优先于 S。
    always_comb begin
        if (m_int_ex_pending) begin
            int_cause = 64'd11;
        end else if (s_int_ex_pending) begin
            int_cause = 64'd9;
        end else if (m_int_sw_pending) begin
            int_cause = 64'd3;
        end else if (s_int_sw_pending) begin
            int_cause = 64'd1;
        end else if (m_int_tm_pending) begin
            int_cause = 64'd7;
        end else begin
            int_cause = 64'd5;
        end
    end

    assign int_to_s = delegated_interrupt(int_cause) && (csr_state.priv_mode != PRIV_M);

    // int_inflight：
    // - 一旦触发 int_raw，置位，直到所有 pending 都清空才复位。
    // - 作用是避免“线保持高电平”时每拍重复触发 trap。
    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            int_inflight <= 1'b0;
        end else if (int_raw) begin
            int_inflight <= 1'b1;
        end else if (!int_pending_any) begin
            int_inflight <= 1'b0;
        end
    end

    AsyncTrapSync async_trap_sync (
        .clk(clk),
        .reset(reset),
        .raw(int_raw),
        .is_interrupt_in(1'b1),
        .pc_in(if_pc),
        .cause_in(int_cause),
        .tval_in(64'b0),
        .trap(async_trap)
    );
    `UNUSED_OK({int_to_s});
endmodule
