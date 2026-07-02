`ifdef VERILATOR
`include "include/common.sv"
`endif

module Divider import common::*; import pipeline::*;(
    input  logic       clk, reset,
    input  logic       valid,
    input  mdu_op_t    op,
    input  u64         op_a,
    input  u64         op_b,
    output u64         result,
    output logic       done,
    output logic       busy
);
    // 状态机
    typedef enum logic [1:0] { IDLE, CALC, FINISH } state_t;
    state_t state;
    logic [5:0] count;
    
    // 寄存器
    logic [128:0] shift_reg; // {carry(1), Remainder(64)，Quotient/Dividend(64)}
    u64  divisor;   // 除数
    u64  dividend_save; // 备份被除数 (用于除以0等特殊情况)

    // 辅助信号
    logic quot_sign, rem_sign;  // 结果符号位
    logic sign_a, sign_b;       // 两个操作数的符号位
    u64 abs_a, abs_b;           // 两个操作数的绝对值
    
    assign busy = (state == CALC) || (state == IDLE && valid);
    assign done = (state == FINISH);
    
    // 准备工作
    always_comb begin
        sign_a = 0;
        sign_b = 0;
        
        if (op == MDU_DIV || op == MDU_REM) begin   
            sign_a = op_a[63];
            sign_b = op_b[63];
        end
        
        abs_a = sign_a ? -op_a : op_a;
        abs_b = sign_b ? -op_b : op_b;
    end
    
    // 时序逻辑
    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            count <= 0;
            shift_reg <= 0;
            divisor <= 0;
            dividend_save <= 0;
            quot_sign <= 0;
            rem_sign <= 0;
        end else begin
            case (state)
                IDLE: begin
                    if (valid) begin
                        state <= CALC;
                        count <= 0;
                        quot_sign <= sign_a ^ sign_b;
                        rem_sign <= sign_a;
                        shift_reg <= {65'b0, abs_a};
                        divisor  <= abs_b;
                        dividend_save <= op_a;
                    end
                end
                
                CALC: begin
                    count <= count + 1;
                    if (count == 63) state <= FINISH;
                    if (shift_reg[127:63] >= {1'b0, divisor}) begin     // 够减：更新余数(减除数)，商左移补1
                        shift_reg <= {{1'b0, shift_reg[126:63]} - {1'b0, divisor}, shift_reg[62:0], 1'b1};
                    end else begin      // 不够减：仅左移补0
                        shift_reg <= {shift_reg[127:0], 1'b0};
                    end
                end
                
                FINISH: begin
                    state <= IDLE;
                end
                
                default: begin
                    state <= IDLE;
                end
            endcase
        end
    end
    
    // 结果输出
    u64 quot, rem;
    always_comb begin
        result = '0;
        quot = shift_reg[63:0];   // 低64位是商
        rem  = shift_reg[127:64]; // 高64位是余数
        
        if (quot_sign) quot = -quot;
        if (rem_sign) rem  = -rem;
        
        // 特殊情况处理
        if (divisor == 0) begin
            quot = '1;             // 除以0，商为全1 (-1)
            rem  = dividend_save;  // 除以0，余数为被除数
        end else if ((op == MDU_DIV || op == MDU_REM) && dividend_save == 64'h8000000000000000 && divisor == '1) begin 
            // 有符号溢出 （只有min_int / -1这一种情况）
            quot = dividend_save;
            rem  = 0;
        end
        
        if (op == MDU_DIV || op == MDU_DIVU) result = quot;
        else result = rem;
    end

endmodule