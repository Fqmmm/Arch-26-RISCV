`ifdef VERILATOR
`include "include/common.sv"
`endif

module FRegFile import common::*;(
    input  logic clk,
    input  logic rst,
    input  u5    raddr1,
    input  u5    raddr2,
    input  u5    raddr3,
    input  u5    waddr,
    input  u64   wdata,
    input  logic we,
    output u64   rdata1,
    output u64   rdata2,
    output u64   rdata3,
    output u64   regs_nxt [31:0]
);
    u64 regs [31:0];

    assign rdata1 = (we && waddr == raddr1) ? wdata : regs[raddr1];
    assign rdata2 = (we && waddr == raddr2) ? wdata : regs[raddr2];
    assign rdata3 = (we && waddr == raddr3) ? wdata : regs[raddr3];

    always_comb begin
        for (int i = 0; i < 32; i++) begin
            if (we && i[4:0] == waddr) begin
                regs_nxt[i] = wdata;
            end else begin
                regs_nxt[i] = regs[i];
            end
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            for (int i = 0; i < 32; i++) regs[i] <= '0;
        end else if (we) begin
            regs[waddr] <= wdata;
        end
    end
endmodule
