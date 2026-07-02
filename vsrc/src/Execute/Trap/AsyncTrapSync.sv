`ifdef VERILATOR
`include "include/common.sv"
`endif

// AsyncTrapSync: 将组合触发条件 raw 打拍为 async_trap 结构体
// 设计约束：
// - trap.raw 为组合透传，供 Execute 同拍 jump 条件判断使用。
// - trap.trap_valid 及 payload 在时钟上沿锁存，供 CSR 提交路径稳定消费。
// - raw=0 时不覆盖 payload，保留上次有效值；消费者需配合 trap_valid 使用。
module AsyncTrapSync import common::*; import pipeline::*;(
    input  logic        clk,
    input  logic        reset,
    // 原始触发（组合）
    input  logic        raw,
    // 触发时要携带的 trap 元信息
    input  logic        is_interrupt_in,
    input  u64          pc_in,
    input  u64          cause_in,
    input  u64          tval_in,
    output async_trap_t trap
);
    assign trap.raw = raw;
    assign trap.raw_is_interrupt = is_interrupt_in;
    assign trap.raw_pc = pc_in;
    assign trap.raw_cause = cause_in;
    assign trap.raw_tval = tval_in;

    // 同步寄存：将本拍 raw 对应的 trap 信息在下一拍稳定输出
    always_ff @(posedge clk) begin
        if (reset) begin
            trap.trap_valid  <= 1'b0;
            trap.is_interrupt <= 1'b0;
            trap.trap_pc     <= '0;
            trap.trap_cause  <= '0;
            trap.trap_tval   <= '0;
        end else begin
            trap.trap_valid <= raw;
            if (raw) begin
                trap.is_interrupt <= is_interrupt_in;
                trap.trap_pc <= pc_in;
                trap.trap_cause <= cause_in;
                trap.trap_tval <= tval_in;
            end
        end
    end
endmodule
