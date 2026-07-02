`ifdef VERILATOR
`include "include/common.sv"
`endif

module StallUnit import common::*; import pipeline::*;(
    input  logic mdu_busy,
    input  logic mem_busy,
    input  logic load_use_hazard,
    input  logic jump_en,
    output hazard_ctrl_t hazard_ctrl
);
    hazard_ctrl_t long_latency_ctrl;    // 处理长延迟阻塞
    hazard_ctrl_t control_ctrl;         // 预留给控制冒险（分支/跳转 flush，也许是下一次lab?）
    hazard_ctrl_t data_ctrl;            // 预留给数据冒险（比如 load-use）

    always_comb begin
        long_latency_ctrl = '0;
        control_ctrl = '0;
        data_ctrl = '0;

        if (mdu_busy) begin
            long_latency_ctrl.stall_IF = 1'b1;
            long_latency_ctrl.stall_ID = 1'b1;
            long_latency_ctrl.stall_EX = 1'b1;
            long_latency_ctrl.flush_MEM = 1'b1; // 在 EX 后插入气泡
        end else if (mem_busy) begin    // 冻结整条流水线，等待内存
            long_latency_ctrl.stall_IF = 1'b1;
            long_latency_ctrl.stall_ID = 1'b1;
            long_latency_ctrl.stall_EX = 1'b1;
            long_latency_ctrl.stall_MEM = 1'b1;
        end

        // load-use 冒险：load 在 EX 阶段，依赖指令在 ID 阶段
        // 需要 stall IF/ID 一拍，并 flush EX 插入气泡
        if (load_use_hazard) begin
            data_ctrl.stall_IF = 1'b1;
            data_ctrl.stall_ID = 1'b1;
            data_ctrl.flush_EX = 1'b1;
        end

        if (jump_en) begin
            control_ctrl.flush_IF = 1'b1;  
            control_ctrl.flush_ID = 1'b1;  
        end

        hazard_ctrl = long_latency_ctrl | control_ctrl | data_ctrl;
    end
endmodule
