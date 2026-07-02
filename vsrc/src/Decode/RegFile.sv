`ifdef VERILATOR
`include "include/common.sv"
`endif

module RegFile import common::*;(
    input logic clk,
    input logic rst,
    input logic [4:0] raddr1,           // 读地址1
    input logic [4:0] raddr2,           // 读地址2
    input logic [4:0] waddr,            // 写入地址
    input logic [63:0] wdata,           // 写入数据
    input logic we,                     // 写使能
    output logic [63:0] rdata1,         // 读出数据1
    output logic [63:0] rdata2,         // 读出数据2
    output logic [63:0] regs_nxt [31:0] // 用于Difftest
);
    logic [63:0] regs [31:0];   // 内部数组

    // 读
    // 为了防止同一周期读+写同一寄存器，加入bypass逻辑
    assign rdata1 = (raddr1 == 0) ? 64'b0 :
                    ((we && waddr != 0 && waddr == raddr1) ? wdata : regs[raddr1]);
    assign rdata2 = (raddr2 == 0) ? 64'b0 :
                    ((we && waddr != 0 && waddr == raddr2) ? wdata : regs[raddr2]);

    // Difftest逻辑
    always_comb begin
        for (int i = 0; i < 32; i++) begin
            if (i == 0) begin
                regs_nxt[i] = 64'b0;
            end else if (we && (i[4:0] == waddr) && waddr != 0) begin
                regs_nxt[i] = wdata;
            end else begin
                regs_nxt[i] = regs[i];
            end
        end
    end

    // 写
    always_ff @(posedge clk) begin
        if (rst) begin
            for (int i = 0; i < 32; i++) regs[i] <= 0;
        end else if (we && waddr != 0) begin
            regs[waddr] <= wdata;
        end
    end

endmodule
