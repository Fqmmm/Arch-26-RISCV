`ifdef VERILATOR
`include "include/common.sv"
`endif

module MDU import common::*; import pipeline::*;(
    input  logic       clk, reset,
    input  logic       start,   // start=1开始计算，并从 IDLE 状态进入 CALC 状态
    input  mdu_op_t    op,
    input  u64         src_a,
    input  u64         src_b,
    input  logic       is_word,
    output u64         result,
    output logic       done,    // FINISH状态时done=1
    output logic       busy     // IDLE或CALC状态时busy=1
);
    // Decoding
    logic is_div, is_rem, is_mul;
    assign is_div = (op == MDU_DIV || op == MDU_DIVU);
    assign is_rem = (op == MDU_REM || op == MDU_REMU);
    assign is_mul = ~(is_div | is_rem);
    
    // 确定操作数
    u64 op_a, op_b;
    always_comb begin
        if (is_word) begin      // 32位操作
            if (op == MDU_DIV || op == MDU_REM) begin // signed 32, 符号位扩展
                op_a = {{32{src_a[31]}}, src_a[31:0]};
                op_b = {{32{src_b[31]}}, src_b[31:0]};
            end else if (op == MDU_DIVU || op == MDU_REMU) begin // unsigned 32, 零扩展
                op_a = {32'b0, src_a[31:0]};
                op_b = {32'b0, src_b[31:0]};
            end else begin // 无论是把操作数当成unsigned还是signed，两个 N 位数相乘，其结果的低 N 位永远是完全相同的
                           // mulw不区分unsigned和signed
                           // 但是保险起见，做一个符号扩展
                op_a = {{32{src_a[31]}}, src_a[31:0]};
                op_b = {{32{src_b[31]}}, src_b[31:0]};
            end
        end else begin      // 64位操作
            op_a = src_a;
            op_b = src_b;
        end
    end

    // 实例化乘法器和除法器
    u64 mul_result, div_result;
    logic mul_done, div_done;
    logic mul_busy, div_busy;
    
    Multiplier mul_inst (
        .clk(clk),
        .reset(reset),
        .valid(start && is_mul),
        .op(op),
        .op_a(op_a),
        .op_b(op_b),
        .result(mul_result),
        .done(mul_done),
        .busy(mul_busy)
    );
    
    Divider div_inst (
        .clk(clk),
        .reset(reset),
        .valid(start && (is_div || is_rem)),
        .op(op),
        .op_a(op_a),
        .op_b(op_b),
        .result(div_result),
        .done(div_done),
        .busy(div_busy)
    );
    
    // 输出逻辑
    assign busy = mul_busy || div_busy;
    assign done = mul_done || div_done;
    
    always_comb begin
        result = '0;
        if (is_mul) result = mul_result;
        else        result = div_result;
        
        // Word Truncation
        if (is_word) begin
            result = {{32{result[31]}}, result[31:0]};
        end
    end
    
endmodule
