`ifdef VERILATOR
`include "include/common.sv"
`endif

module Multiplier import common::*; import pipeline::*;(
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
    logic [128:0] shift_reg;    // {Carry(1), Product(64), Multiplier(64)}          
    u64  multiplicand;          // 被乘数
    logic result_invert;        // 结果是否需要取反
    
    assign busy = (state == CALC) || (state == IDLE && valid);
    assign done = (state == FINISH);
    
    // 辅助信号
    logic sign_a, sign_b;
    u64 abs_a, abs_b;

    always_comb begin
        // a和b是否为负数，1=负数
        sign_a = 0; 
        sign_b = 0;
        
        // 两个操作数的绝对值
        abs_a = sign_a ? -op_a : op_a;
        abs_b = sign_b ? -op_b : op_b;
    end
    
    // 时序逻辑
    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            count <= 0;
            shift_reg <= 0;
            multiplicand <= 0;
            result_invert <= 0;
        end else begin
            case (state)
                IDLE: begin
                    if (valid) begin
                        state <= CALC;
                        count <= 0;
                        result_invert <= sign_a ^ sign_b;
                        shift_reg <= {65'b0, abs_a}; 
                        multiplicand <= abs_b;
                    end
                end
                
                CALC: begin
                    count <= count + 1;
                    if (count == 63) state <= FINISH;
                    if (shift_reg[0]) begin     // 加法并移位
                        shift_reg <= {1'b0, {1'b0, shift_reg[127:64]} + {1'b0, multiplicand}, shift_reg[63:1]};
                    end else begin
                        // 仅移位
                        shift_reg <= {1'b0, shift_reg[128:1]}; 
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
    assign result = result_invert ? -shift_reg[63:0] : shift_reg[63:0];   // 取低位结果

endmodule